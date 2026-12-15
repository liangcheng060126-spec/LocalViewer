import com.mikepenz.aboutlibraries.plugin.DuplicateMode
import com.mikepenz.aboutlibraries.plugin.DuplicateRule
import java.util.regex.Pattern

val isRelease: Boolean
    get() = gradle.startParameter.taskNames.any { it.contains("Release") }

plugins {
    alias(libs.plugins.ehviewer.android.application)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
    alias(libs.plugins.aboutlibraries)
    alias(libs.plugins.aboutlibrariesAndroid)
    alias(libs.plugins.baselineprofile)
}

// App ships all three ABIs in release; HDR *convert codecs* (jxr/avif/jxl/uhdr)
// are only compiled into arm64-v8a + x86_64 (see CMake EHVIEWER_HDR_CODECS).
// armeabi-v7a still gets libehviewer.so (archive/rust) with HDR JNI stubs.
val supportedAbis = arrayOf("arm64-v8a", "x86_64", "armeabi-v7a")
// Ship JPEG XL export by default; allow smaller builds with -PjxlEncoder=false.
val jxlEncoderEnabled = providers.gradleProperty("jxlEncoder").map(String::toBoolean).getOrElse(true)
// Daily Windows builds reuse the matching release JNI library. Native source
// builds remain available with -PrebuildNative=true on a configured host.
val rebuildNative = providers.gradleProperty("rebuildNative").map(String::toBoolean).getOrElse(false)
val localAbis = providers.gradleProperty("localAbis").getOrElse("arm64-v8a").split(',')
val isLocalRelease = gradle.startParameter.taskNames.any { it.contains("LocalRelease") }

// GitHub release APKs: LocalViewer-<tag>-{default|easytier}-<abi>.apk
// Product flavor stays "default"; channel identifies the installed build family.
val releaseChannel = if (
    file("src/main/jniLibs/arm64-v8a/libeasytier_android_jni.so").exists()
) {
    "easytier"
} else {
    "default"
}

android {
    if (rebuildNative) sourceSets.getByName("main").jniLibs.setSrcDirs(emptyList<String>())
    splits {
        abi {
            isEnable = true
            reset()
            if (isRelease && !isLocalRelease) {
                // EasyTier release is arm64-only (matches GitHub asset naming).
                if (releaseChannel == "easytier") {
                    include("arm64-v8a")
                    isUniversalApk = false
                } else {
                    include(*supportedAbis)
                    isUniversalApk = true
                }
            } else {
                include(*localAbis.toTypedArray())
            }
        }
    }

    val signConfig = signingConfigs.create("release") {
        storeFile = File(projectDir.path + "/keystore/androidkey.jks")
        storePassword = "000000"
        keyAlias = "key0"
        keyPassword = "000000"
        enableV3Signing = true
        enableV4Signing = true
    }

    val sourceHasGit = rootProject.file(".git").exists()
    val commitSha = if (sourceHasGit) providers.exec {
        commandLine = "git rev-parse --short=7 HEAD".split(' ')
    }.standardOutput.asText.get().trim() else "archive"

    val commitTime = if (sourceHasGit) providers.exec {
        commandLine = "git log -1 --format=%ct".split(' ')
    }.standardOutput.asText.get().trim() else "0"

    val repoName = if (sourceHasGit) providers.exec {
        commandLine = "git remote get-url origin".split(' ')
    }.standardOutput.asText.get().trim().removePrefix("https://github.com/").removePrefix("git@github.com:")
        .removeSuffix(".git") else "zmz125000/LocalViewer"

    val snapshot = !hasProperty("release")

    defaultConfig {
        applicationId = "moe.tarsin.localviewer"
        versionCode = 51
        versionName = if (snapshot) {
            "1.14.17.1-SNAPSHOT"
        } else {
            "1.14.17.1"
        }
        buildConfigField("boolean", "SNAPSHOT", "$snapshot")
        buildConfigField("boolean", "JXL_ENCODER_ENABLED", "$jxlEncoderEnabled")
        if (rebuildNative) {
            externalNativeBuild {
                cmake {
                    arguments += "-DEHVIEWER_JXL_ENCODER=${if (jxlEncoderEnabled) "ON" else "OFF"}"
                }
            }
        }
        buildConfigField("String", "RAW_VERSION_NAME", "\"$versionName\"")
        // Local patch revisions track the same official release for update checks.
        buildConfigField("String", "UPSTREAM_VERSION_NAME", "\"1.14.17\"")
        buildConfigField("String", "COMMIT_SHA", "\"$commitSha\"")
        buildConfigField("long", "COMMIT_TIME", commitTime)
        buildConfigField("String", "REPO_NAME", "\"$repoName\"")
        buildConfigField("String", "RELEASE_CHANNEL", "\"$releaseChannel\"")
        ndk {
            if (isRelease && !isLocalRelease) {
                if (releaseChannel != "easytier") {
                    abiFilters.addAll(supportedAbis)
                }
            }
            if (rebuildNative) debugSymbolLevel = "FULL"
        }
    }

    flavorDimensions += "api"

    productFlavors {
        create("default") {
            minSdk = 31
        }
    }

    if (rebuildNative) {
        externalNativeBuild {
            cmake {
                path = File("src/main/cpp/CMakeLists.txt")
            }
        }
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
    }

    packaging {
        dex {
            useLegacyPackaging = false
        }
        jniLibs {
            excludes += "**/libdatastore_shared_counter.so" // DataStore multi-process
            // Release JNI libraries are already stripped; no NDK is required.
            if (!rebuildNative) keepDebugSymbols += "**/*.so"
        }
        resources {
            // Required by Layout Inspector
            pickFirsts += "/META-INF/androidx.compose.ui_ui.version"

            excludes += listOf(
                "/META-INF/**",
                "/kotlin/**",
                "**.txt",
                "**.bin",
            )
        }
    }

    androidResources {
        ignoreAssetsPatterns += listOf(
            "!composepreference.preference.generated.resources",
        )
        generateLocaleConfig = true
        localeFilters += listOf(
            "zh",
            "zh-rCN",
            "zh-rHK",
            "zh-rTW",
            "es",
            "ja",
            "ko",
            "fr",
            "de",
            "th",
            "tr",
            "nb-rNO",
        )
    }

    dependenciesInfo.includeInApk = false

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles("proguard-rules.pro")
            signingConfig = signConfig
        }
        debug {
            applicationIdSuffix = ".debug"
        }
        create("localRelease") {
            initWith(buildTypes.getByName("release"))
            matchingFallbacks += listOf("release")
            // Preserve the installed local app's identity and signing key.
            applicationIdSuffix = ".debug"
            signingConfig = signingConfigs.getByName("debug")
            isDebuggable = false
        }
        create("benchmarkRelease") {
            initWith(buildTypes.getByName("release"))
            matchingFallbacks += listOf("release")
            applicationIdSuffix = ".benchmark"
            signingConfig = signingConfigs.getByName("debug")
            isDebuggable = false
        }
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }

    namespace = "com.hippo.ehviewer"
}

baselineProfile {
    mergeIntoMain = true
}

dependencies {
    implementation(projects.core.data)
    implementation(projects.core.i18n)
    implementation(projects.core.ui)

    // https://developer.android.com/jetpack/androidx/releases/activity
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.biometric)
    implementation(libs.androidx.browser)
    implementation(libs.androidx.webkit)
    implementation(libs.androidx.window)

    implementation(libs.compose.destinations.core)
    ksp(libs.compose.destinations.compiler)

    implementation(libs.compose.preference) {
        // R8 won't remove it because it adds a content provider
        exclude(group = "org.jetbrains.compose.components", module = "components-resources")
    }

    implementation(libs.androidx.core)
    implementation(libs.androidx.exifinterface)
    implementation(libs.androidx.core.splashscreen)

    implementation(libs.androidx.datastore)

    // https://developer.android.com/jetpack/androidx/releases/lifecycle
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.lifecycle.compose)

    // https://developer.android.com/jetpack/androidx/releases/paging
    implementation(libs.androidx.paging.compose)

    // https://developer.android.com/jetpack/androidx/releases/room
    implementation(libs.androidx.room.paging)

    implementation(libs.smbj)
    implementation(libs.zxing.core)
    // Share enumeration: in-house [MsSrvsShareEnum] (NetrShareEnum over IPC$), no dcerpc.
    testImplementation("junit:junit:4.13.2")
    implementation(libs.material.motion.core)
    implementation(libs.material.kolor)

    implementation(libs.bundles.splitties)

    implementation(libs.logcat)

    implementation(libs.diff)

    implementation(libs.aboutlibraries.core)
    implementation(libs.aboutlibraries.compose.m3)

    implementation(libs.reorderable)

    implementation(platform(libs.arrow.stack))
    implementation(libs.bundles.arrow)

    // https://coil-kt.github.io/coil/changelog/
    implementation(platform(libs.coil.bom))
    implementation(libs.bundles.coil)
    implementation(libs.apng.animation)

    implementation(libs.telephoto.zoomable)

    // Built-in video player (PlayerView controls); local/network via StreamDocumentProvider.
    implementation(libs.androidx.media3.exoplayer)
    implementation(libs.androidx.media3.inspector.frame)
    implementation(libs.androidx.media3.effect)
    implementation(libs.androidx.media3.ui)
    implementation(projects.media3Ffmpeg)

    // Cronet (app HTTP) + Android HUC fallback.
    implementation(libs.ktor.client.android)
    // WebDAV PROPFIND: CIO HTTP/1.1, OkHttp HTTP/2 (Advanced toggle). Both accept custom methods.
    implementation(libs.ktor.client.cio)
    implementation(libs.ktor.client.okhttp)

    implementation(libs.bundles.kotlinx.serialization)

    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.datetime)

    coreLibraryDesugaring(libs.desugar)

    implementation(libs.androidx.profileinstaller)
    "baselineProfile"(project(":benchmark"))

    debugImplementation(libs.compose.ui.tooling)
    implementation(libs.compose.ui.tooling.preview)
}

kotlin {
    compilerOptions {
        optIn.addAll(
            "coil3.annotation.ExperimentalCoilApi",
            "me.saket.telephoto.ExperimentalTelephotoApi",
        )
    }
}

ksp {
    arg("compose-destinations.codeGenPackageName", "com.hippo.ehviewer.ui")
}

aboutLibraries {
    collect {
        includePlatform = false
    }
    library {
        exclusionPatterns.add(Pattern.compile("org\\.jetbrains\\.(?:compose|androidx)\\..*"))
        duplicationMode = DuplicateMode.MERGE
        duplicationRule = DuplicateRule.GROUP
    }
}
