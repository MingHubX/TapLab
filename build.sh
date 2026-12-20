#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-TapLab.app}"
if [[ "$app" != *.app || -L "$app" ]]; then
    echo "Choose an application bundle path ending in .app" >&2
    exit 1
fi
if [[ -e "$app" ]]; then
    existing=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)
    if [[ "$existing" != local.taplab.studio ]]; then
        echo "Refusing to overwrite a non-TapLab bundle: $app" >&2
        exit 1
    fi
fi
swift build -c release
bin=$(swift build -c release --show-bin-path)
target="$app/Contents"
mkdir -p "$target/MacOS" "$target/Resources" .build/TapLab.iconset
cp Tools/Info.plist "$target/"
install -m 755 "$bin/TapLab" "$target/MacOS/TapLab"
# Remove the linker debug map, which contains absolute paths on the build machine.
strip -S "$target/MacOS/TapLab"
cp Sources/TapLab/Samples/*.wav "$target/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md "$target/Resources/"
swift Tools/Icon.swift .build/TapLab.iconset
iconutil -c icns .build/TapLab.iconset -o "$target/Resources/TapLab.icns"
# A stable development signature lets macOS recognize TapLab across rebuilds.
identity="${TAPLAB_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity=$(security find-identity -v -p codesigning | awk '
        /"Apple Development: / { id = $2; count++ }
        END { if (count == 1) print id }
    ')
fi
if [[ -z "$identity" ]]; then
    echo "Using ad hoc signing. Set TAPLAB_SIGN_IDENTITY for stable Input Monitoring permissions." >&2
    identity="-"
fi
codesign --force --sign "$identity" --timestamp=none "$app"
codesign --verify --strict "$app"
echo "Built $app"
