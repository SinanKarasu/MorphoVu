# First App Store release

Goal, stated 2026-12-26: a free app on the App Store, with all its sources on GitHub,
around the first week of January 2027. Findings below are from the same day.

It is also a demo, meant to raise interest, and perhaps to support a request to MIT for
permission to include scmutils. Until there is written permission, no scmutils code goes
in.

## Scope

Decided 2026-12-26: Vision Pro only, with the Workbench and Projections tabs. The Mac
version waits; it needs the App Sandbox, which is off for macOS today.

2026-12-28: work on the Mac version began. The `MorphoVu` target now also builds for
macOS: the same two tabs, App Sandbox and hardened runtime on. The full app stays
a development tool, because it carries the experiments and turns the sandbox off. The Vision
Pro icon is in `Assets.xcassets`; the Mac icon is `MorphoVuStore/AppIcon.icon`, made from
the same three layers.

Same day, names settled: the released app is MorphoVu everywhere. The full app is
MorphoVu Lab, target `MorphoVuLab`, with its own bundle identifier `org.bozuk.MorphoVuLab`,
so both can be installed together. The store files are in `MorphoVuStore`.

The `MorphoVu` target is the store version. The
files it takes from the `MorphoVu` folder are listed one by one, so a new file has to be
added to the target on purpose. `MORPHOVU_STORE` is defined in it.

## Entering maps

2026-12-28: the formula field became a map editor with its own keyboard, and models can be
moved by hand on Vision Pro. See `MapEditor.md`. The store app therefore needs a fourth
package, MathInputCore, which has to be published before a fresh download builds again.
DiffLangSwift needs its branch `maps-from-charts` for the same reason.

## Before submitting

- [x] Confirm the scope
- [x] A target with only that scope (9.9 MB in Release for the simulator)
- [x] App icon: three layers for visionOS, and an Icon Composer file for the Mac
- [ ] Release build on a real Vision Pro; check speed and the size of the immersive space
- [x] Privacy manifest: no tracking, no data collected
- [ ] Privacy policy page, support page
- [ ] Screenshots, description, keywords, age rating
- [ ] Notices for the included libraries, shown in the app or shipped with it

## Before the sources are complete on GitHub

- [x] DiffLangSwift is public since 2026-12-26: github.com/SinanKarasu/DiffLangSwift.
      It starts with one commit; the earlier history stays local
- [x] DiffLangSwift has the MIT license, and the packages it needs are public:
      ANTLRLanguageKit, LanguageWorkbench and JuliaCore. It builds from clean clones
- [x] SpatialInput is public, and ManifoldCore has the commits the app needs
- [x] `MorphoVuStore.xcodeproj` holds only the store app and needs four packages, so it
      can be built from a download; the README gives the folder layout.
      `scripts/make_store_project.py` makes it from the full project
- [x] CPPSymEngine has the MIT license, like SymEngine itself
- [x] CPPSymEngine includes the Boost headers it needs, so Homebrew is not required

Only the full development project still needs these:

- [ ] MathInputCore has no repository
- [ ] LispPadCore, swift-lispkit and swift-markdownkit have local commits not yet pushed
- [ ] DrJitCore, ManifoldCore, MathInputCore, TektonParsers and MorphoVu have uncommitted
      changes

## Licenses

A search of the app bundle found no GPL text. SymEngine is configured with Boost
integers, not GMP. The GPL text in its license file covers Bison output and comes with an
exception for that use. SymPy and mpmath are BSD. This was a search, not a legal review.
