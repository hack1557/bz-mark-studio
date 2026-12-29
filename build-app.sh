#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR_PARENT="$(dirname "$SCRIPT_DIR")"
ASSETS_DIR="${WATERMARK_ASSETS_DIR:-$SCRIPT_DIR/assets}"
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

for arch in $BUILD_ARCHS; do
  echo "编译 $arch ..."
  swiftc -O \
    -target "${arch}-apple-macos13.0" \
    "$SCRIPT_DIR/src/main.swift" \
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

for f in \
  "AppIcon.icns" \
  "羊年HNY标识-B缩小30%-微调透明底.png" \
  "横图2027水印（透明底）.png" \
  "竖图2027水印（透明底）.png"
do
  if [[ ! -f "$ASSETS_DIR/$f" ]]; then
    echo "缺少水印文件：$ASSETS_DIR/$f" >&2
    exit 1
  fi
  cp "$ASSETS_DIR/$f" "$RESOURCES_DIR/$f"
done

codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo "完成：$APP_DIR"
