#!/bin/bash
# Build the static, display-only toolkits used by the native reader.
set -euo pipefail
cd "$(dirname "$0")/.."
version=7.9.3
archive="build/native/occt-$version.tar.gz"
source="build/native/OCCT-7_9_3"
build=build/native/static
mkdir -p build/native
verify_archive() {
    local checksum=5ecf094ec6b12d5413dfb851d8c3590c354058aee556e32e408bdfbf8c357d57
    printf '%s  %s\n' "$checksum" "$1" | shasum -a 256 -c -
}

if [[ ! -f "$archive" ]] || ! verify_archive "$archive"; then
    download=$(mktemp "$archive.part.XXXXXX")
    trap 'rm -f "$download"' EXIT
    curl --fail --location --retry 2 "https://codeload.github.com/Open-Cascade-SAS/OCCT/tar.gz/refs/tags/V7_9_3" -o "$download"
    verify_archive "$download"
    mv "$download" "$archive"
fi
if [[ ! -f "$source/CMakeLists.txt" ]]; then
    tar -xzf "$archive" -C build/native
fi
cmake -S "$source" -B "$build" -G "Unix Makefiles" \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_EXPORT_NO_PACKAGE_REGISTRY=ON \
    -DCMAKE_BUILD_TYPE=Release -DBUILD_LIBRARY_TYPE=Static -DBUILD_USE_PCH=ON \
    -DBUILD_INCLUDE_SYMLINK=ON -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
    "-DCMAKE_CXX_FLAGS=-isystem $(xcrun --show-sdk-path)/usr/include/c++/v1" \
    -DBUILD_MODULE_FoundationClasses=OFF -DBUILD_MODULE_ModelingData=OFF \
    -DBUILD_MODULE_ModelingAlgorithms=OFF -DBUILD_MODULE_Visualization=OFF \
    -DBUILD_MODULE_ApplicationFramework=OFF -DBUILD_MODULE_DataExchange=OFF \
    -DBUILD_MODULE_DETools=OFF -DBUILD_MODULE_Draw=OFF \
    "-DBUILD_ADDITIONAL_TOOLKITS=TKDESTEP TKMesh" \
    -DUSE_TBB=OFF -DUSE_FREETYPE=OFF -DUSE_OPENGL=OFF -DUSE_TK=OFF
# Archive only the toolkits the reader links. No viewer, CAD editor or exporter
# is required at runtime. /fast builds a static archive without GUI dependencies.
make -C "$build" -j"${STEP_BUILD_JOBS:-$(getconf _NPROCESSORS_ONLN)}" \
    TKernel/fast TKMath/fast TKG2d/fast TKG3d/fast TKGeomBase/fast TKBRep/fast \
    TKGeomAlgo/fast TKTopAlgo/fast TKMesh/fast TKShHealing/fast TKXSBase/fast TKDESTEP/fast TKDE/fast
