#!/usr/bin/env bash
set -euo pipefail

APP_NAME="LimpiaMac"
BUNDLE_ID="com.personal.LimpiaMac"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Compilando $APP_NAME (Universal arm64 + x86_64)..."
cd "$ROOT_DIR"

swift build -c release --arch arm64 --arch x86_64

BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "ERROR: No se encontró el binario compilado en $BIN_PATH" >&2
  exit 1
fi

echo "==> Arquitectura del binario:"
lipo -info "$BIN_PATH" || true

echo "==> Creando estructura del paquete $APP_NAME.app..."
rm -rf "$DIST_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

echo "==> Generando icono nativo AppIcon.icns..."
ICON_TMP="$DIST_DIR/icon_build"
ICONSET_DIR="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICON_TMP/AppIcon-1024.png"

for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$ICON_TMP/AppIcon-1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  double=$((sz * 2))
  sips -z "$double" "$double" "$ICON_TMP/AppIcon-1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICON_TMP"

echo "==> Escribiendo Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>es</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
EOF

SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
KEYCHAIN_PATH="${KEYCHAIN_PATH:-}"

if [[ -n "$SIGNING_IDENTITY" ]]; then
  echo "==> Firmando con certificado estable: $SIGNING_IDENTITY"
  SIGN_ARGS=(--force --deep --timestamp=none --sign "$SIGNING_IDENTITY")
  if [[ -n "$KEYCHAIN_PATH" ]]; then
    SIGN_ARGS+=(--keychain "$KEYCHAIN_PATH")
  fi
  codesign "${SIGN_ARGS[@]}" "$APP_DIR"
else
  echo "==> Firmando localmente (ad-hoc). Configura MACOS_SIGNING_CERT_P12 para conservar permisos de privacidad entre versiones."
  codesign --force --deep --sign - "$APP_DIR"
fi
codesign --verify --deep --strict "$APP_DIR"

echo "==> Empaquetando ZIP..."
(cd "$DIST_DIR" && ditto -c -k --sequesterRsrc --keepParent "$APP_NAME.app" "$APP_NAME-Universal.zip")

echo "==> Empaquetando DMG..."
DMG_STAGE="$DIST_DIR/dmg_stage"
mkdir -p "$DMG_STAGE"
cp -R "$APP_DIR" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DIST_DIR/$APP_NAME-Universal.dmg" >/dev/null
rm -rf "$DMG_STAGE"

echo "==> Listo!"
ls -lh "$DIST_DIR"
