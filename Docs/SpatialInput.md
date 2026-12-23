# Spatial input

The main geometry scene now uses sibling SpatialInput's `SpatialInputRealityKit`
product. On Vision Pro, pair Muse, allow accessory tracking, point at a surface,
and click the primary button. A yellow marker and model-local metre coordinates
confirm the probe; haptics play if supported. Tracking loss requires release
before activation can resume. The readout includes normalized tip/side pressure.

**Grab model** enables Apple's native ManipulationComponent and disables custom
orbit while active. macOS retains its existing mouse/scroll behavior. The math
keyboard remains standard SwiftUI controls; custom expression hit-testing can use
the optional MathInputSpatial bridge without changing mathematical editing rules.

See `../../Packages/SpatialInput/Docs/Integration.md` from the project root for
research sources, package boundaries, lifecycle, and on-device test steps.
All shared packages must be present in the documented sibling layout on another
Mac; this task has not published a new remote package dependency.
