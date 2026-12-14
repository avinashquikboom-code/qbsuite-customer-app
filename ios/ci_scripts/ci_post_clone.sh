#!/bin/bash
# Xcode Cloud post-clone script for the Flutter iOS app.
# Xcode Cloud does not have Flutter, and Flutter/ephemeral, Flutter/Generated.xcconfig
# and ios/Pods are gitignored, so they must be generated here before Xcode resolves packages.
set -euo pipefail

FLUTTER_VERSION="3.47.3"
FLUTTER_HOME="$HOME/flutter"

echo "Installing Flutter ${FLUTTER_VERSION}"
git clone https://github.com/flutter/flutter.git --depth 1 -b "${FLUTTER_VERSION}" "${FLUTTER_HOME}"
export PATH="${FLUTTER_HOME}/bin:${PATH}"

flutter --version
flutter precache --ios

cd "${CI_PRIMARY_REPOSITORY_PATH}"
flutter pub get

# Generates ios/Flutter/Generated.xcconfig and ios/Flutter/ephemeral/ (including the
# FlutterGeneratedPluginSwiftPackage that the Xcode project references).
flutter build ios --config-only --release --no-codesign

cd "${CI_PRIMARY_REPOSITORY_PATH}/ios"
if ! command -v pod >/dev/null 2>&1; then
  brew install cocoapods
fi
pod install
