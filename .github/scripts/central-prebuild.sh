#!/usr/bin/env bash
# Same personal patch and NDK setup as build-personal-apk.yml / setup_jdk.
set -euo pipefail
unzip -o patch.zip -d .
sed -i "s/applicationId 'io.github.friesi23.mhabit'/applicationId 'io.github.friesi23.mhabit.personal'/" android/app/build.gradle
grep -q "io.github.friesi23.mhabit.personal" android/app/build.gradle
revision=$(sed -n 's/^app\.ndkVersion=//p' android/gradle.properties)
ndk_dir="$ANDROID_HOME/ndk/${revision:?Missing app.ndkVersion in android/gradle.properties}"
if [ ! -f "$ndk_dir/source.properties" ]; then
  "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "ndk;$revision"
fi
echo "ANDROID_NDK_HOME=$ndk_dir" >> "$GITHUB_ENV"
