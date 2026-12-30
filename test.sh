#!/bin/bash
# Add --live to also list real TailRemote machines.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" $(ls Sources/*.swift | grep -v App.swift) Tests/main.swift -o build/tests
build/tests "$@"
