#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/direct"
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
DEV_DIR="$(xcode-select -p)"

if [[ -d "$DEV_DIR/Platforms/MacOSX.platform/Developer/Library/Frameworks/Testing.framework" ]]; then
    FRAMEWORKS_DIR="$DEV_DIR/Platforms/MacOSX.platform/Developer/Library/Frameworks"
    DEV_USR_LIB="$DEV_DIR/Platforms/MacOSX.platform/Developer/usr/lib"
    TESTING_PLUGIN="$DEV_DIR/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing"
elif [[ -d "$DEV_DIR/Library/Developer/Frameworks/Testing.framework" ]]; then
    FRAMEWORKS_DIR="$DEV_DIR/Library/Developer/Frameworks"
    DEV_USR_LIB="$DEV_DIR/Library/Developer/usr/lib"
    TESTING_PLUGIN="$DEV_DIR/usr/lib/swift/host/plugins/testing"
else
    echo "Error: Testing.framework not found under $DEV_DIR" >&2
    exit 1
fi

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/tmp/clang-module-cache}"
mkdir -p "$BUILD_DIR"

echo "==> Compiling BikeRidesCore..."
swiftc -swift-version 6 \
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

ENTRY_FILE="$BUILD_DIR/TestMain.swift"
trap 'rm -f "$ENTRY_FILE"' EXIT
cat > "$ENTRY_FILE" <<'SWIFT'
import Darwin
import Testing

@main
struct BikeRidesTestRunner {
    static func main() async {
        let status: CInt = await Testing.__swiftPMEntryPoint()
        exit(status)
    }
}
SWIFT

echo "==> Compiling BikeRidesCoreTests..."
swiftc -swift-version 6 \
    -target "$TARGET" \
    -sdk "$SDK_PATH" \
    -module-name BikeRidesCoreTests \
    -I "$BUILD_DIR" \
    -L "$BUILD_DIR" \
    -lBikeRidesCore \
    -F "$FRAMEWORKS_DIR" \
    -framework Testing \
    -plugin-path "$TESTING_PLUGIN" \
    -Xlinker -rpath -Xlinker "$BUILD_DIR" \
    -Xlinker -rpath -Xlinker "$FRAMEWORKS_DIR" \
    -Xlinker -rpath -Xlinker "$DEV_USR_LIB" \
    -parse-as-library \
    -o "$BUILD_DIR/BikeRidesCoreTestsRunner" \
    "$ROOT_DIR"/Tests/BikeRidesCoreTests/*.swift \
    "$ENTRY_FILE"

echo "==> Running Swift Testing suite..."
"$BUILD_DIR/BikeRidesCoreTestsRunner" "$@"
