#!/bin/bash
# Tests the iPad app's code on a Mac; Xcode's command line tools are enough.
# Pass a folder to also save pictures of the floating dial there.
set -euo pipefail
cd "$(dirname "$0")/.."
SDK=$(xcrun --sdk macosx --show-sdk-path)
IOS="$SDK/System/iOSSupport"
FLAGS=(-swift-version 5 -target "$(uname -m)-apple-ios17.0-macabi" -sdk "$SDK" -Fsystem "$IOS/System/Library/Frameworks"
       -I "$IOS/usr/lib/swift" -L "$IOS/usr/lib/swift")
rm -rf build/tests
mkdir -p build/tests
cp ../index.html build/tests/
xcrun swiftc "${FLAGS[@]}" -typecheck App/*.swift &     # the whole app, including what the tests don't run
check=$!
xcrun swiftc "${FLAGS[@]}" App/{Countdown,DialImage,Alerts,DialPage}.swift tests/main.swift -o build/tests/run
wait "$check"
build/tests/run "$@"
