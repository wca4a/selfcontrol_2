#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -d Pods ]]; then pod install; fi
mkdir -p build
xcodebuild -workspace SelfControl.xcworkspace -scheme SelfControl -configuration Debug \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO \
  MACOSX_DEPLOYMENT_TARGET=12.0 ONLY_ACTIVE_ARCH=YES ENABLE_DEBUG_DYLIB=NO build >build/build.log 2>&1 || {
  tail -n 70 build/build.log >&2; exit 1;
}
app="$(pwd)/build/DerivedData/Build/Products/Debug/SelfControl.app"
mkdir -p "$app/Contents/Resources"
cp scripts/install-local.sh "$app/Contents/Resources/install-local.sh"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName SelfControl Schedule' "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :SUEnableAutomaticChecks false' "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Delete :SUFeedURL' "$app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :SCLocalScheduleBuild bool true' "$app/Contents/Info.plist" 2>/dev/null || true
# Sign nested executables and frameworks before the outer application.
while IFS= read -r -d '' framework; do /usr/bin/codesign --force --sign - "$framework"; done < <(find "$app/Contents/Frameworks" -maxdepth 1 -name '*.framework' -print0)
/usr/bin/codesign --force --sign - "$app/Contents/MacOS/selfcontrol-cli"
/usr/bin/codesign --force --sign - "$app/Contents/Library/LaunchServices/org.eyebeam.selfcontrold"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --deep --strict "$app"
deliverable="$(pwd)/build/SelfControl Schedule.app"
/usr/bin/ditto "$app" "$deliverable"
printf 'Built %s\n' "$deliverable"
