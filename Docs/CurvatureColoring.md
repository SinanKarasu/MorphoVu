# Curvature coloring artifacts

Status: open, to be revisited. Written 2026-12-23. Only the workaround is in place.

## Question

Coloring solids by curvature shows artifacts that depend on mesh resolution.
Would an exponential color scale, which swallows small curvature changes, help?

## Finding

Not for this artifact. The speckle is not small variation in curvature. It comes
from wrong curvature values, and they are large.

Gaussian curvature reported by `Solid.meshData(includingCurvature:curvatureRefinement:)`:

| Shape | Refinement | ManifoldCore | Min | Max | Samples with abs(K) < 0.05 |
| --- | --- | --- | --- | --- | --- |
| Sphere, K = 1 | Off (1) | either | 0.99 | 1.01 | 0% |
| Sphere, K = 1 | 3× (former default) | with pending edit | 0 | 9.05 | 88% |
| Sphere, K = 1 | 3× (former default) | with `SmoothOut` | 0.93 | 1.07 | 0% |
| Torus, K from −4.60 to 2.37 | Off (1) | either | −4.57 | 2.37 | 8% |
| Torus, K from −4.60 to 2.37 | 3× (former default) | with pending edit | −41.1 | 21.4 | 89% |
| Torus, K from −4.60 to 2.37 | 3× (former default) | with `SmoothOut` | −4.62 | 2.39 | 2% |

Sphere: radius 1, 64 segments. Torus: radii 1 and 0.32, 72 × 24 segments.

## Cause

The "pending edit" is the uncommitted change to
`Packages/ManifoldCore/Sources/ManifoldBridge/ManifoldBridge.cpp` that replaces
`SmoothOut(45.0).Refine(n)` with `Refine(n)`. It was made because `SmoothOut`
rounds sharp shapes such as the cone.

Plain subdivision adds points inside flat triangles, where curvature is zero, and
leaves all of the curvature at the original corners. More refinement makes the
spikes larger. An exponential scale would push the zeros down further and leave
the spikes standing out.

The same edit makes `scripts/CurvaturePresetIntegrationTests.swift` fail with
"sphere must be positively curved".

## Workaround

Anticipatory Refinement now defaults to Off, marked with a `TODO:` in
`MorphoWorkbenchState.swift`. The other levels remain available in the Mesh
popover and still show the artifact. Restore the 3× default after step 1.

## Proposed steps

1. **Fix refinement in ManifoldCore.** Compute curvature on the original mesh and
   interpolate it across the points that refinement adds. The shape stays exact
   and the colors stay smooth. This reworks the pending edit. Check that the cone
   keeps its shape and that `CurvaturePresetIntegrationTests` passes again.
2. **Use exact curvature for formula solids.** SymEngine can supply second
   derivatives as well, so curvature would not depend on mesh resolution. The two
   sheets are offset from the formula's surface, so their curvature needs the
   offset-surface correction, and the edge walls need separate treatment.
3. **Add a scale that compresses small values.** Use a signed power curve,
   `sign(K) * pow(abs(K) / maximum, p)` with p around 2. It is gentler than an
   exponential and keeps zero at the middle color. Add it as a third
   `CurvatureScaleMode`. The existing "Signed asinh" does the opposite: it
   exaggerates small values.

Do step 3 after step 1. Before that, it would hide correct values and keep the
wrong ones.
