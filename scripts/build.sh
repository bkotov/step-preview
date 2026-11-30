#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modules
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/STEP Preview.app/Contents"
mkdir -p "$app/MacOS"
flags=(-fobjc-arc -O2 -Wall -mmacosx-version-min=13.0 "-fmodules-cache-path=$PWD/build/modules")
xcrun clang "${flags[@]}" src/Host.m -framework Cocoa -o "$app/MacOS/StepPreview"
cp Packaging/Host.plist "$app/Info.plist"
build_number=$(plutil -extract CFBundleVersion raw "$app/Info.plist")
xcrun clang "${flags[@]}" scripts/step-types.m -framework Foundation -framework UniformTypeIdentifiers -o build/step-types
build/step-types > build/step-types.txt

build_extension() {
    local name="$1" controller="$2" plist="$3"
    shift 3
    local extension="$app/PlugIns/$name.appex/Contents"
    mkdir -p "$extension/MacOS"
    xcrun clang "${flags[@]}" -fapplication-extension -Wl,-e,_NSExtensionMain \
        "$controller" src/StepModel.m src/MeshCache.m build/native/NativeMesh.o "${native_libs[@]}" \
        -Wl,-dead_strip -lc++ -framework Cocoa -framework SceneKit \
        "$@" -o "$extension/MacOS/$name"
    cp "$plist" "$extension/Info.plist"
    plutil -insert CFBundleVersion -string "$build_number" "$extension/Info.plist"
    while IFS= read -r identifier; do
        if [[ "$identifier" != org.iso.step && "$identifier" != com.bambulab.step ]]; then
            /usr/libexec/PlistBuddy -c "Add :NSExtension:NSExtensionAttributes:QLSupportedContentTypes: string $identifier" "$extension/Info.plist"
        fi
    done < build/step-types.txt
    codesign --force --sign - --options runtime --entitlements Packaging/Sandbox.entitlements "${extension%/Contents}"
}

./scripts/build-occt.sh
occt=build/native/static
xcrun clang++ "${flags[@]}" -std=c++17 -fapplication-extension -c \
    -isystem "$(xcrun --show-sdk-path)/usr/include/c++/v1" -isystem "$occt/include/opencascade" \
    src/NativeMesh.mm -o build/native/NativeMesh.o
native_libs=("$occt"/mac64/clang/lib/lib*.a)
mkdir -p "$app/Resources/Licenses/OpenCascade"
cp Packaging/StepPreview.icns "$app/Resources/"
cp build/native/OCCT-7_9_3/{LICENSE_LGPL_21.txt,OCCT_LGPL_EXCEPTION.txt} "$app/Resources/Licenses/OpenCascade/"

build_extension StepQuickLook src/PreviewController.m Packaging/Extension.plist -framework QuickLookUI
build_extension StepThumbnail src/ThumbnailProvider.m Packaging/Thumbnail.plist -framework QuickLookThumbnailing -framework Metal
codesign --force --sign - --options runtime --entitlements Packaging/Sandbox.entitlements "${app%/Contents}"
codesign --verify --deep --strict "${app%/Contents}"
mkdir -p "build/STEP Preview.app"
rsync -a --delete "${app%/Contents}/" "build/STEP Preview.app/"
echo "Built $PWD/build/STEP Preview.app"
