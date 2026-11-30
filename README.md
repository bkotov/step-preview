# STEP Preview

Select a solid or surface model with a `.step` or `.stp` extension in Finder and press **Space**. Drag to orbit and scroll or pinch to zoom. Finder also shows model thumbnails when **Show icon preview** is enabled in View Options. Previews and thumbnails use one neutral gray material for all parts. The interactive preview uses the system Quick Look backdrop in light and dark appearance.

| Quick Look in light mode | Quick Look in dark mode | Finder thumbnail |
| :---: | :---: | :---: |
| ![Pivot bracket in a light Quick Look window](assets/quick-look-bracket.png) | ![Drive flange in a dark Quick Look window](assets/quick-look-flange.png) | <img src="assets/pulley-thumbnail.png" alt="Guide pulley thumbnail" width="150"> |

## Build and install

STEP Preview is distributed as source. The build requires macOS 13 or later, the Apple Command Line Tools, and CMake. The first build downloads the pinned Open Cascade 7.9.3 source, verifies its SHA-256 checksum, and compiles the static libraries for the current Mac. Subsequent builds reuse those files. The installed app previews files offline. Each build automatically signs the app and its extensions locally. These ad-hoc signatures do not expire or require an Apple Developer account.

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

## License

STEP Preview is licensed under the [MIT License](LICENSE).

The build downloads [Open Cascade 7.9.3](https://github.com/Open-Cascade-SAS/OCCT/tree/V7_9_3), which is licensed under the GNU LGPL 2.1 with the Open CASCADE exception. The build includes both upstream license files in the app.
