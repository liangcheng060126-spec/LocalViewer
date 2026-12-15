param([switch]$Offline, [switch]$Online, [switch]$Check, [switch]$DebugBuild, [switch]$Detailed, [string]$Abi = 'arm64-v8a')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not $env:JAVA_HOME -or -not (Test-Path "$env:JAVA_HOME\bin\java.exe")) {
    throw 'Set JAVA_HOME to your JDK 25 installation.'
}
if (-not $env:ANDROID_HOME) {
    $env:ANDROID_HOME = if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
}
if (-not (Test-Path "$env:ANDROID_HOME\platforms\android-37*\android.jar")) {
    throw 'Set ANDROID_HOME to an Android SDK with platform 37 installed.'
}
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
$gradle = if ($env:GRADLE_HOME) { Join-Path $env:GRADLE_HOME 'bin\gradle.bat' } else { Join-Path $PSScriptRoot 'gradlew.bat' }
if (-not (Test-Path $gradle)) { throw 'Check GRADLE_HOME or use the Gradle wrapper.' }
$native = Get-Content (Join-Path $PSScriptRoot 'native-prebuilt.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($targetAbi in $Abi.Split(',')) {
    $expected = $native.libraries | Where-Object abi -eq $targetAbi
    if (-not $expected) { throw "Unsupported ABI: $targetAbi" }
    $library = Join-Path $PSScriptRoot "app\src\main\jniLibs\$targetAbi\libehviewer.so"
    if ((Get-FileHash $library -Algorithm SHA256).Hash -ne $expected.sha256) { throw "Native library checksum mismatch: $targetAbi" }
    if ($expected.ffmpegSha256) {
        $ffmpeg = Join-Path $PSScriptRoot "media3-ffmpeg\src\main\jniLibs\$targetAbi\libffmpegJNI.so"
        if ((Get-FileHash $ffmpeg -Algorithm SHA256).Hash -ne $expected.ffmpegSha256) { throw "FFmpeg library checksum mismatch: $targetAbi" }
    }
}
$task = if ($Check) { 'help' } elseif ($DebugBuild) { 'assembleDefaultDebug' } else { 'assembleDefaultLocalRelease' }
$buildArgs = @('--no-daemon','--console=plain','--max-workers=1','--init-script','local-network.init.gradle', $task, '-PrebuildNative=false', "-PlocalAbis=$Abi", '-Dorg.gradle.internal.http.connectionTimeout=15000', '-Dorg.gradle.internal.http.socketTimeout=15000', '-Dhttps.protocols=TLSv1.2', '-Djdk.tls.client.protocols=TLSv1.2')
if (-not $DebugBuild -and -not $Check) { $buildArgs += '-Prelease' }
if ($Offline -and $Online) { throw 'Choose Offline or Online, not both.' }
if (-not $Online) { $buildArgs += '--offline' }
if ($Detailed) { $buildArgs += '--info' }
$proxy = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
if ($proxy.ProxyEnable -eq 1 -and $proxy.ProxyServer -match '^([^:;]+):(\d+)$') {
    $buildArgs += "-Dhttp.proxyHost=$($Matches[1])", "-Dhttp.proxyPort=$($Matches[2])", "-Dhttps.proxyHost=$($Matches[1])", "-Dhttps.proxyPort=$($Matches[2])"
}
Write-Host 'LocalViewer Windows build: Java 25 + existing Android SDK + prebuilt JNI.'
$ErrorActionPreference = 'Continue'
& $gradle @buildArgs 2>&1 | Tee-Object -FilePath (Join-Path $PSScriptRoot 'build-local.log')
$result = $LASTEXITCODE
if ($result -eq 0 -and -not $Check) {
    $variant = if ($DebugBuild) { 'debug' } else { 'localRelease' }
    $metadata = Get-Content "app\build\outputs\apk\default\$variant\output-metadata.json" -Raw | ConvertFrom-Json
    $builtVersion = $metadata.elements[0].versionName -replace '-SNAPSHOT$', ''
    Get-ChildItem "app\build\outputs\apk\default\$variant" -Filter '*.apk' | ForEach-Object {
        $suffix = if ($DebugBuild) { '-debug.apk' } else { '.apk' }
        $outputName = $_.Name -replace '^app-default-', "LocalViewer-$builtVersion-local-" -replace '-(?:debug|localRelease).apk$', $suffix
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $PSScriptRoot $outputName) -Force
    }
}
exit $result
