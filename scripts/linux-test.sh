#!/usr/bin/env bash
# Testet die UI-freie Logik (Core, ToolKit, ToolDawarich, ShareFeature-Logik) unter Linux mit Swift 6.2.
# Lokal:  docker run --rm -v "$PWD/Packages/DevroeberKit":/pkg -v "$PWD/scripts":/scripts -w /pkg swift:6.2 bash /scripts/linux-test.sh
set -euo pipefail
work=$(mktemp -d)
cp -r Sources Tests "$work/"
cd "$work"
rm -rf Sources/ToolChrome Sources/WebTools Sources/AppFeature Sources/DesignSystem Sources/AppleServices Sources/AppleIntelligence Sources/ToolFilesharing Sources/ToolYtdl Sources/ToolUpscaler Sources/ToolDiktat Sources/ToolServerMonitor
cat > Package.swift <<'PKG'
// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "LinuxCheck", targets: [
    .target(name: "Core"),
    .target(name: "ToolDawarich"),
    .testTarget(name: "ToolDawarichTests", dependencies: ["ToolDawarich"]),
    .target(name: "ToolKit", dependencies: ["Core"]),
    .target(name: "ShareFeature"),
    .testTarget(name: "ShareFeatureTests", dependencies: ["ShareFeature"]),
    .testTarget(name: "CoreTests", dependencies: ["Core"]),
    .testTarget(name: "ToolKitTests", dependencies: ["ToolKit"]),
])
PKG
swift test
