# STEP Preview

Select a solid or surface model with a `.step` or `.stp` extension in Finder and press **Space**. Drag to orbit and scroll or pinch to zoom. Finder also shows model thumbnails when **Show icon preview** is enabled in View Options. Previews and thumbnails share the same lighting and neutral gray material. Thumbnails have a transparent background. The interactive preview uses the system Quick Look backdrop in light and dark appearance.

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

## Preview performance

Finder previews and thumbnails accept STEP files up to 64 MiB. Open Cascade loads a model’s entities into memory before it can simplify its geometry. Both extensions check the file size before importing it. Open larger assemblies directly in a CAD application.

On an Apple Silicon Mac running macOS 15.8.3, three uncached STEP files showed their first shaded frame in **0.42–0.89 seconds**. In a separate test, Quick Look switched through six uncached files at 125 ms intervals. The final selection appeared in **1.16–1.73 seconds** across three runs. File complexity and hardware affect these timings.

- **First open.** The native Open Cascade reader preserves units and assembly placements, repairs faces in parallel, and builds a simplified triangle mesh for SceneKit. If a face needs edges from its neighbours, the reader retries with the connected shape. A preview can omit tiny faces when their combined area is at most 0.01% of the square of the model’s longest visible dimension.
- **Repeat opens.** The interactive preview caches meshes by file content, so reopening an unchanged file skips STEP conversion. Cache cleanup runs in the background and trims the cache to 128 entries and 128 MiB.

## License

STEP Preview is licensed under the [MIT License](LICENSE).

The build downloads [Open Cascade 7.9.3](https://github.com/Open-Cascade-SAS/OCCT/tree/V7_9_3), which is licensed under the GNU LGPL 2.1 with the Open CASCADE exception. The build includes both upstream license files in the app.
