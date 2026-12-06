#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="BikeRides"
BUNDLE_ID="com.local.BikeRides"
BUILD_DIR="$ROOT_DIR/.build/release-direct"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/tmp/clang-module-cache}"
mkdir -p "$BUILD_DIR"

echo "==> Compiling BikeRidesCore (release)..."
swiftc -O -swift-version 6 \
    -target "$TARGET" \
    -sdk "$SDK_PATH" \
    -module-name BikeRidesCore \
    -emit-library \
    -emit-module \
    -emit-module-path "$BUILD_DIR/BikeRidesCore.swiftmodule" \
    -o "$BUILD_DIR/libBikeRidesCore.dylib" \
    -Xlinker -install_name -Xlinker @rpath/libBikeRidesCore.dylib \
    -lsqlite3 \
    "$ROOT_DIR"/Sources/BikeRidesCore/*.swift \
    "$ROOT_DIR"/Sources/BikeRidesCore/Persistence/*.swift \
    "$ROOT_DIR"/Sources/BikeRidesCore/CSV/*.swift

echo "==> Compiling BikeRidesApp (release)..."
swiftc -O -swift-version 6 \
    -target "$TARGET" \
    -sdk "$SDK_PATH" \
    -module-name BikeRidesApp \
    -I "$BUILD_DIR" \
    -L "$BUILD_DIR" \
    -lBikeRidesCore \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -framework SwiftUI \
    -framework AppKit \
    -framework UniformTypeIdentifiers \
    -parse-as-library \
    -o "$BUILD_DIR/$APP_NAME" \
    "$ROOT_DIR"/Sources/BikeRidesApp/*.swift

echo "==> Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$FRAMEWORKS_DIR" "$RESOURCES_DIR"
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
cp "$BUILD_DIR/libBikeRidesCore.dylib" "$FRAMEWORKS_DIR/libBikeRidesCore.dylib"
chmod +x "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>BikeRides</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> Generating macOS AppIcon.icns..."
swift - "$RESOURCES_DIR/AppIcon.icns" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outputPath = CommandLine.arguments[1]
let entries: [(tag: String, px: Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
]

func renderPNG(size px: Int) -> Data? {
    let s = CGFloat(px)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.22
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()
    let colors = [
        CGColor(colorSpace: colorSpace, components: [0.08, 0.56, 0.45, 1.0])!,
        CGColor(colorSpace: colorSpace, components: [0.06, 0.34, 0.58, 1.0])!,
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp geometric bicycle emblem
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.96])!)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(max(1.2, s * 0.045))

    let wheelRadius = s * 0.14
    let leftWheel = CGPoint(x: s * 0.30, y: s * 0.36)
    let rightWheel = CGPoint(x: s * 0.70, y: s * 0.36)
    let crank = CGPoint(x: s * 0.48, y: s * 0.36)
    let seatTop = CGPoint(x: s * 0.42, y: s * 0.60)
    let headTop = CGPoint(x: s * 0.62, y: s * 0.60)

    ctx.addEllipse(in: CGRect(x: leftWheel.x - wheelRadius, y: leftWheel.y - wheelRadius, width: wheelRadius * 2, height: wheelRadius * 2))
    ctx.addEllipse(in: CGRect(x: rightWheel.x - wheelRadius, y: rightWheel.y - wheelRadius, width: wheelRadius * 2, height: wheelRadius * 2))
    ctx.strokePath()

    ctx.move(to: leftWheel)
    ctx.addLine(to: crank)
    ctx.addLine(to: seatTop)
    ctx.addLine(to: leftWheel)
    ctx.move(to: crank)
    ctx.addLine(to: headTop)
    ctx.addLine(to: seatTop)
    ctx.move(to: rightWheel)
    ctx.addLine(to: headTop)
    ctx.move(to: CGPoint(x: seatTop.x - s * 0.05, y: seatTop.y + s * 0.03))
    ctx.addLine(to: CGPoint(x: seatTop.x + s * 0.05, y: seatTop.y + s * 0.03))
    ctx.move(to: headTop)
    ctx.addLine(to: CGPoint(x: headTop.x + s * 0.06, y: headTop.y + s * 0.05))
    ctx.addLine(to: CGPoint(x: headTop.x + s * 0.11, y: headTop.y + s * 0.03))
    ctx.strokePath()
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let mutableData = CFDataCreateMutable(nil, 0)!
    guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil) else {
        return nil
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return mutableData as Data
}

func bigEndianUInt32(_ value: UInt32) -> Data {
    var be = value.bigEndian
    return Data(bytes: &be, count: 4)
}

var body = Data()
for entry in entries {
    if let png = renderPNG(size: entry.px) {
        body.append(entry.tag.data(using: .ascii)!)
        body.append(bigEndianUInt32(UInt32(png.count + 8)))
        body.append(png)
    }
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
icns.append(bigEndianUInt32(UInt32(body.count + 8)))
icns.append(body)
try icns.write(to: URL(fileURLWithPath: outputPath))
SWIFT

echo "==> Ad-hoc code signing bundle..."
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "==> Done! Launch with:"
echo "    open \"$APP_BUNDLE\""
