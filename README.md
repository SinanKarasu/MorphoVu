# MorphoVu

See the geometry of curved surfaces in space, on Apple Vision Pro and the Mac.

- **Workbench**: choose a shape or enter a map, and see its curvature in color.
- **Projections**: unroll a sphere into the plane, or invert a torus until it becomes a
  Dupin cyclide, and watch what that does to small circles. Open the picture as a model on
  your table, or stand next to it at full size.

The derivatives are exact: the formulas are differentiated symbolically, then compiled for
drawing.

## Build it

You need Xcode with the visionOS SDK. The project finds its packages in folders next to
it, so clone everything into this layout:

```sh
mkdir -p MorphoVuSources/Packages MorphoVuSources/ProjectsGitHub
cd MorphoVuSources/Packages
git clone https://github.com/SinanKarasu/SpatialInput.git
git clone https://github.com/SinanKarasu/MathInputCore.git
git clone https://github.com/SinanKarasu/ManifoldCore.git
git clone https://github.com/SinanKarasu/CPPSymEngine.git
git clone https://github.com/SinanKarasu/ANTLRLanguageKit.git
git clone https://github.com/SinanKarasu/LanguageWorkbench.git
git clone https://github.com/SinanKarasu/JuliaCore.git
cd ../ProjectsGitHub
git clone https://github.com/SinanKarasu/DiffLangSwift.git
git clone https://github.com/SinanKarasu/MorphoVu.git
open MorphoVu/MorphoVuStore.xcodeproj
```

Choose the `MorphoVu` scheme, and a Vision Pro simulator or your Mac. To run on a real Vision Pro,
set your own team and bundle identifier under Signing & Capabilities.

`MorphoVu.xcodeproj` also has MorphoVu Lab, the development app, with experiments and more
packages. Some of those are not published yet, so it does not open from a fresh download.

## More

- [How the tensor pictures work](Docs/TensorPictures.md)
- [The map editor](Docs/MapEditor.md)
- [Curvature coloring](Docs/CurvatureColoring.md)

MIT License, see [LICENSE](LICENSE).
