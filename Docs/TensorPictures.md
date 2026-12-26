# Tensor pictures

Started 2026-12-26. The aim is to help people see tensors and what they do, on Vision
Pro first and in a window on the Mac. The reasons for the approach are in DiffLang's
`Docs/DesignDecisions.md`, under "Pictures come first" and "One 3D scene, several
sources".

## The scene

`SpatialDiagram` holds curves, arrows, surfaces and labels in mathematical units, with z
up. It does not know RealityKit. `SpatialDiagramEntity` draws it. Keep them apart: a
TikZ reader should be able to produce a `SpatialDiagram`, and an exporter to read one.

## Projections of a sphere

The Projections tab unrolls the unit sphere into the plane and carries small circles
along by the derivative of the map. The two arrows are images of unit vectors, and their
labels are the stretches.

The sphere does not flatten by moving points along straight lines. It *grows*: with
curvature a, from 1 down to 0, the image is part of a sphere of radius 1/a that touches
the plane at a fixed point. Written in (x, y, z) on the unit sphere:

- Stereographic: (2x, 2y, 2a(1 + z)) / ((1 − z) + a²(1 + z))
- Equal-area: (x s, y s, a(1 + z)) with s = √((2 − a²(1 + z)) / (1 − z))

So circles stay round, or areas stay equal, at *every* moment and not only at the end.
Neither formula has a special case at a = 0 or at the point of contact, and neither uses
coordinates on the sphere. They are DiffLang text in `SphereProjection.formula`, and
SymEngine differentiates them.

What is shown stops 120° from the point of contact, because the opposite pole goes to
infinity in the stereographic map. The rest of the sphere is left open.

On Vision Pro the model opens in a volume beside the controls, and "Stand on the Map"
opens an immersive space at full size: the sphere is 2 m high and unrolls toward the
viewer. The stereographic plane, 3.5 m in radius, reaches under the viewer's feet; the
equal-area one, 1.7 m, stops a meter short. The sphere stands to the left, because in
front it hid the controls, including the button to leave.

## Inversion of a torus

The third example turns a torus into a Dupin cyclide. As with the sphere, points do not
move along straight lines: the *center* of the inversion moves. With the center at
(−1/b, 0, 0), infinitely far away at b = 0, the map is

    p ↦ (p + b |p|² e₁) / (1 + 2b x + b² |p|²)

This is the inversion in the sphere around that center through the origin, seen in the
mirror x ↦ −x. Without the mirror the map could not start as the identity, because an
inversion turns a left hand into a right hand. So every shape on the way is an inversion
of the torus, and is itself a cyclide. The grid lines around the tube and along the ring
are circles, and they stay exact circles.

The center stops at a distance of 2.86 (b = 0.35). At 1.4 it touches the torus, whose
image then reaches infinity. The formula is DiffLang text in `TorusInversionMap.formula`.

`SpaceMap` differentiates and evaluates such a formula, and holds the drawing that the
examples share. A new example needs its map, its picture, and a case in
`ProjectionExample`.

## Things that went wrong

- `ViewThatFits` around a `RealityView` lost the first frame on the Mac. Nothing showed
  until something changed. Choose the layout directly.
- visionOS opens extra windows and immersive spaces only if the app declares multiple
  scenes: `INFOPLIST_KEY_UIApplicationSceneManifest_Generation` for `xros*` and
  `xrsimulator*`.
- With the room hidden there is no light except what the scene brings.

## Checks

`scripts/run_integration_test.sh TensorPictureTests` checks roundness, equal area,
the closed forms, the derivative, and which way the triangles face. For the inversion it
also compares with the definition, and checks that the grid stays made of circles. It also prints the
time per frame. On the development Mac an unoptimized build takes about 21 ms for
the sphere and 44 ms for the torus. The Release build has not been timed.

## Next

1. Catenoid to helicoid: the ellipses do not change at all.
2. A TikZ reader, tried on the four examples of TikZ3DLab.

Also open: grabbing and turning the model by hand on Vision Pro.
