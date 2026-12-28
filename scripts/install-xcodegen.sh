#!/usr/bin/env bash
set -euo pipefail
version=2.44.1
checksum=a2e905fb68446e9bb4008cdfe2e13e3f176d0cbcca828b71770f8e53fca91b73
tools_dir="$PWD/build/tools"
mkdir -p "$tools_dir"
curl -fL --retry 4 --retry-delay 3 \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip" \
  -o "$tools_dir/xcodegen.zip"
echo "$checksum  $tools_dir/xcodegen.zip" | shasum -a 256 -c -
ditto -x -k "$tools_dir/xcodegen.zip" "$tools_dir"
generator="$tools_dir/xcodegen/bin/xcodegen"
chmod +x "$generator"
test "$("$generator" --version)" = "Version: $version"
"$generator" generate --spec project.yml
