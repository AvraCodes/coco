#!/usr/bin/env bash
# Build Release, install to /Applications, forget stray Debug copies, relaunch.
set -euo pipefail
cd "$(dirname "$0")/.."
DD="$PWD/build/install-dd"
xcodegen generate --spec app/project.yml >/dev/null
xcodebuild -project app/Coco.xcodeproj -scheme Coco -configuration Release -derivedDataPath "$DD" build \
  | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
pkill -x Coco || true
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# Stray builds share the bundle id; unregister them so Spotlight/open always pick /Applications.
mdfind "kMDItemFSName == 'Coco.app'" | grep -v '^/Applications/' | while read -r app; do "$LSREG" -u "$app" || true; done
rm -rf /Applications/Coco.app
cp -R "$DD/Build/Products/Release/Coco.app" /Applications/
"$LSREG" -f /Applications/Coco.app
open /Applications/Coco.app
echo "installed /Applications/Coco.app"
