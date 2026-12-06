#!/bin/zsh
set -euo pipefail

cd -- "${0:A:h:h}"
configuration=${1:-release}
swift build --configuration "$configuration"
product_dir=$(swift build --configuration "$configuration" --show-bin-path)
app="$PWD/dist/经纬.app"
resources="$app/Contents/Resources"

mkdir -p "$app/Contents/MacOS" "$resources"
cp LICENSE "$resources/LICENSE"
if [[ "$configuration" == release ]]; then
    if [[ "$(uname -m)" == arm64 ]]; then
        secondary_arch=x86_64
        secondary_dir=.build/intel
    else
        secondary_arch=arm64
        secondary_dir=.build/apple-silicon
    fi
    secondary_args=(--configuration release --triple "${secondary_arch}-apple-macosx14.0" --scratch-path "$secondary_dir")
    swift build "${secondary_args[@]}"
    secondary_product_dir=$(swift build "${secondary_args[@]}" --show-bin-path)
    lipo -create "$product_dir/Jingwei" "$secondary_product_dir/Jingwei" -output "$app/Contents/MacOS/Jingwei"
else
    cp "$product_dir/Jingwei" "$app/Contents/MacOS/Jingwei"
fi

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleDisplayName</key><string>经纬</string>
    <key>CFBundleExecutable</key><string>Jingwei</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>local.jingwei.workspace</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>经纬</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

if [[ ! -f "$resources/AppIcon.icns" || Scripts/AppIcon.swift -nt "$resources/AppIcon.icns" ]]; then
    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' EXIT
    iconset="$scratch/AppIcon.iconset"
    mkdir "$iconset"
    swift Scripts/AppIcon.swift "$scratch/icon.png"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$scratch/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z "$double" "$double" "$scratch/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$resources/AppIcon.icns"
fi

codesign --force --sign - "$app"
codesign --verify "$app"
printf '%s\n' "$app"
