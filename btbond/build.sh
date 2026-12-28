#!/bin/sh
# Builds btbond.apk without Gradle. Needs JDK 17+, Android SDK build-tools
# (aapt2, d8, zipalign, apksigner) and platforms/android-3x/android.jar.
# Example (Git Bash on Windows):
#   SDK=C:/Users/me/android-sdk BT=36.0.0 API=36 KS=~/.android/debug.keystore ./build.sh
set -e
: "${SDK:?set SDK to the Android SDK folder}"; BT=${BT:-36.0.0}; API=${API:-36}
KS=${KS:-$HOME/.android/debug.keystore}; KSPASS=${KSPASS:-android}
T=$SDK/build-tools/$BT; JAR=$SDK/platforms/android-$API/android.jar
D8=$T/d8; SIGN=$T/apksigner
[ -f "$D8.bat" ] && D8=$D8.bat; [ -f "$SIGN.bat" ] && SIGN=$SIGN.bat   # Windows SDK ships .bat wrappers
cd "$(dirname "$0")"; rm -rf build; mkdir -p build/classes build/pkg
javac -source 17 -target 17 -cp "$JAR" -d build/classes src/local/btbond/MainActivity.java
"$D8" --min-api 31 --lib "$JAR" --output build/pkg $(find build/classes -name '*.class')
"$T/aapt2" link --manifest AndroidManifest.xml -I "$JAR" -o build/unsigned.apk
(cd build/pkg && jar uf ../unsigned.apk classes.dex)
"$T/zipalign" -f 4 build/unsigned.apk build/aligned.apk
"$SIGN" sign --ks "$KS" --ks-pass "pass:$KSPASS" --out btbond.apk build/aligned.apk
echo "built $(pwd)/btbond.apk"
