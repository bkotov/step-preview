# STEP Preview

Select a solid or surface model with a `.step` or `.stp` extension in Finder and press **Space**. Drag to orbit and scroll or pinch to zoom. Finder also shows model thumbnails when **Show icon preview** is enabled in View Options. Previews and thumbnails use one neutral gray material for all parts. The interactive preview uses the system Quick Look backdrop in light and dark appearance.

## Build and install

The build requires macOS 13 or later, the Apple Command Line Tools, and CMake. The first build downloads the pinned Open Cascade 7.9.3 source, verifies its SHA-256 checksum, and compiles the static libraries for the current Mac. Subsequent builds reuse those files. The installed app previews files offline.

```sh
./scripts/build.sh
mkdir -p ~/Applications
rsync -a --delete 'build/STEP Preview.app/' "$HOME/Applications/STEP Preview.app/"
open "$HOME/Applications/STEP Preview.app"
```

Keep the app in Applications so Finder can load its embedded extension. On macOS 15, the switch is under **System Settings → General → Login Items & Extensions → Quick Look**. To uninstall, move the app to the Trash.

The app declares support for both STEP filename extensions. The build also detects file type identifiers registered by installed CAD software. If a new CAD app changes how Finder identifies STEP files, rebuild and install again.

## Implementation

Both sandboxed extensions contain a native Open Cascade reader. It transfers the STEP units and assembly placements, repairs each face’s boundaries independently, and tessellates the faces in parallel. The simplified triangles are combined into a single SceneKit geometry before display. The interactive preview caches meshes by file content, up to 128 entries or 128 MiB, so reopening an unchanged model skips STEP conversion. The thumbnail provider uses the same scene and lighting, with a transparent background. If a trimmed face collapses during tessellation, the preview can omit it when the combined omitted surface area is at most 0.01% of the square of the visible model’s longest dimension. If this pass cannot produce a preview, the native reader repairs the connected shape with its shared edges and applies the same limit to the resulting mesh.

The native dependency comes from [Open Cascade 7.9.3](https://github.com/Open-Cascade-SAS/OCCT/tree/V7_9_3). Its license and linking exception are bundled in the app. The build signs the app locally for use on the build machine.
