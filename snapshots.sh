#!/bin/bash
# Draws every interface state to build/states-light.png and build/states-dark.png.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" $(ls Sources/*.swift | grep -v App.swift) Tests/Snapshots/main.swift -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker Info.plist -o build/snapshots
build/snapshots
