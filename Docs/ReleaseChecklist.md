# First App Store release

Goal, stated 2026-12-26: a free app on the App Store, with all its sources on GitHub,
around the first week of January 2027. Findings below are from the same day.

## Proposed scope

Vision Pro only, with the Workbench and Projections tabs. Leave the Keyboard, Python,
CSym, Runtime and Kelvin CAS tabs out of the release build. They are experiments, and
Python and LispKit are about 150 MB of the 215 MB debug app. The Mac version can follow:
it needs the App Sandbox, which is off for macOS today.

## Before submitting

- [ ] Confirm the scope above
- [ ] App icon: the icon set has no images, and visionOS needs a layered one
- [ ] Release build on a real Vision Pro; check speed and the size of the immersive space
- [ ] Privacy manifest (none yet), privacy policy page, support page
- [ ] Screenshots, description, keywords, age rating
- [ ] Notices for the included libraries, shown in the app or shipped with it

## Before the sources are complete on GitHub

- [ ] DiffLangSwift has no repository and no license file of its own
- [ ] MathInputCore and SpatialInput have no repository
- [ ] CPPSymEngine is public without a license file at the top
- [ ] KelvinCAS, LispPadCore and ManifoldCore have local commits not yet pushed
- [ ] DrJitCore, ManifoldCore, MathInputCore, SpatialInput and TektonParsers have
      uncommitted changes, and so does MorphoVu
- [ ] Packages are found by local path, so a fresh clone does not build. Use package URLs
      or document the folder layout, then try it from a clean clone

## Licenses

A search of the app bundle found no GPL text. SymEngine is configured with Boost
integers, not GMP. The GPL text in its license file covers Bison output and comes with an
exception for that use. SymPy and mpmath are BSD. This was a search, not a legal review.
