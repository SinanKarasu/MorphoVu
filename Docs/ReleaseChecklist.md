# First App Store release

Goal, stated 2026-12-26: a free app on the App Store, with all its sources on GitHub,
around the first week of January 2027. Findings below are from the same day.

It is also a demo, meant to raise interest, and perhaps to support a request to MIT for
permission to include scmutils. Until there is written permission, no scmutils code goes
in.

## Scope

Decided 2026-12-26: Vision Pro only, with the Workbench and Projections tabs. The Mac
version waits; it needs the App Sandbox, which is off for macOS today.

The `MorphoVuVision` target is the store version. It has the same bundle identifier as
the full `MorphoVu` app, so only one of them can be installed on a device at a time. The
files it takes from the `MorphoVu` folder are listed one by one, so a new file has to be
added to the target on purpose. `MORPHOVU_STORE` is defined in it.

## Before submitting

- [x] Confirm the scope
- [x] A target with only that scope (9.9 MB in Release for the simulator)
- [ ] App icon: the icon set has no images, and visionOS needs a layered one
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
- [x] `MorphoVuVision.xcodeproj` holds only the store app and needs three packages, so it
      can be built from a download; the README gives the folder layout.
      `scripts/make_vision_project.py` makes it from the full project
- [x] CPPSymEngine has the MIT license, like SymEngine itself
- [ ] CPPSymEngine needs the Boost headers from Homebrew, which the README says. Including
      them in the package would remove that step

Only the full development project still needs these:

- [ ] MathInputCore has no repository
- [ ] LispPadCore, swift-lispkit and swift-markdownkit have local commits not yet pushed
- [ ] DrJitCore, ManifoldCore, MathInputCore, TektonParsers and MorphoVu have uncommitted
      changes

## Licenses

A search of the app bundle found no GPL text. SymEngine is configured with Boost
integers, not GMP. The GPL text in its license file covers Bison output and comes with an
exception for that use. SymPy and mpmath are BSD. This was a search, not a legal review.
