# Local development packages

MorphoVu's eight direct Swift package references now resolve to sibling checkouts under `/Volumes/GitHubDeveloper/Packages`:

`SpatialInput`, `MathInputCore`, `ManifoldCore`, `CPPSymEngine`, `DrJitCore`, `LispPadCore`, `KelvinCAS`, and `TektonParsers`.

`DiffLangSwift` is a ninth, beside MorphoVu in `/Volumes/GitHubDeveloper/ProjectsGitHub`; the formula-to-solid path uses its `DiffLangSwiftCore` and `DiffLangSymEngineAdapter` products.

The existing package reference UUIDs and product bindings were retained. CPPSymEngine, DrJitCore, LispPadCore, KelvinCAS and TektonParsers were switched from remote Git references to local paths. Unrelated work in the project and app source was preserved.

LispPadCore also references local `../swift-lispkit`; that checkout references local `../swift-markdownkit`. The existing local LispKit source expected newer MarkdownKit renderer/configuration APIs than the app's old resolved remote revision supplied. A canonical MarkdownKit checkout was added at `Packages/swift-markdownkit`, upstream revision `1fdcb40c5c49c643b4224937d90978c2ce21aa8c`, and the native macOS build passed with it. Other third-party dependencies continue to resolve normally from their upstream packages.

Check the development wiring without fetching or building:

```sh
python3 scripts/verify_local_packages.py
```

The next app build uses edits in these local sources. Running or installed apps do not hot-update. SwiftPM lock files retain remote dependencies; they are not the source of truth for local path references. Binary artifacts in packages such as DrJitCore still require their own rebuild when their native implementation changes.

Normalization build log: `/tmp/morphovu-local-packages-build.log`. The work continues toward shared DiffLang functions first and Graphite rendering second; no mathematical behavior was changed by the dependency normalization itself.

The visionOS Simulator build also passed (`/tmp/morphovu-local-packages-vision.log`). Two compatibility gaps surfaced when using the newer local sources: MarkdownKit's shared rich-text/math/image implementation needed its UIKit conditions enabled on visionOS, and LispKit's battery query methods needed an unavailable-result fallback on platforms without an implementation. These fixes preserve the existing macOS code paths. The MarkdownKit compatibility work is on local branch `codex/visionos-shared`.
