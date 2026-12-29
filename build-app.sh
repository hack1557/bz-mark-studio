#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR_PARENT="$(dirname "$SCRIPT_DIR")"
ASSETS_DIR="${WATERMARK_ASSETS_DIR:-$SCRIPT_DIR/assets}"
PRIVATE_WATERMARK_DIR="${WATERMARK_SOURCE_DIR:-$APP_DIR_PARENT/private-watermarks}"
ENCRYPTED_WATERMARK_DIR="$ASSETS_DIR/encrypted"
APP_DISPLAY_NAME="水印合成工具"
APP_DIR="$APP_DIR_PARENT/$APP_DISPLAY_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "构建目录：$APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# 同时构建 Apple Silicon 与 Intel 切片，产物可直接在两类 Mac 上运行。
BUILD_ARCHS="${ARCHS:-arm64 x86_64}"
TEMP_BIN_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_BIN_DIR"' EXIT

SWIFT_SOURCES=("$SCRIPT_DIR/src/"*.swift)

for arch in $BUILD_ARCHS; do
  echo "编译 $arch ..."
  swiftc -O \
    -target "${arch}-apple-macos13.0" \
    "${SWIFT_SOURCES[@]}" \
    -o "$TEMP_BIN_DIR/WatermarkTool-$arch" \
    -framework AppKit \
    -framework ImageIO \
    -framework UniformTypeIdentifiers
done

if [[ "$BUILD_ARCHS" == *" "* ]]; then
  lipo -create "$TEMP_BIN_DIR"/WatermarkTool-* -output "$MACOS_DIR/WatermarkTool"
else
  cp "$TEMP_BIN_DIR/WatermarkTool-$BUILD_ARCHS" "$MACOS_DIR/WatermarkTool"
fi

cp "$SCRIPT_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"

if [[ ! -f "$ASSETS_DIR/AppIcon.icns" ]]; then
  echo "缺少应用图标：$ASSETS_DIR/AppIcon.icns" >&2
  exit 1
fi
cp "$ASSETS_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

WATERMARK_PAIRS=()
for base in "Y2027" "H2027" "S2027"; do
  plain="$PRIVATE_WATERMARK_DIR/$base.png"
  encrypted="$ENCRYPTED_WATERMARK_DIR/$base.wmenc"
  if [[ -f "$plain" ]]; then
    WATERMARK_PAIRS+=("$plain" "$RESOURCES_DIR/$base.wmenc")
  elif [[ -f "$encrypted" ]]; then
    cp "$encrypted" "$RESOURCES_DIR/$base.wmenc"
  else
    echo "缺少水印资源：$plain 或 $encrypted" >&2
    exit 1
  fi
done

if [[ ${#WATERMARK_PAIRS[@]} -gt 0 ]]; then
  swift "$SCRIPT_DIR/tools/encrypt_watermarks.swift" "${WATERMARK_PAIRS[@]}"
fi

codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo "完成：$APP_DIR"
