# The map editor

Added 2026-12-28 to the Workbench, for the Mac and Vision Pro.

## A map, not an equation

What is entered is a map F: S → E³ from a surface S with one chart into space. The chart
names two coordinates and holds their ranges, so the domain is part of the map. A graph
z = f(x, y) is the map (x, y) ↦ (x, y, f(x, y)). There is no separate kind of input for
it, and nothing has to be converted when metrics, tensors or a second chart come.

The editor writes a DiffLang program, shown under "In DiffLang":

```text
let E3 = Euclidean(3)
let space = cartesian(E3)
manifold S dimension 2
chart uv on S coordinates (u in (0, 2*π), v in (0, 2*π))
map F on uv → E3 = coordinates(space, [ ... ])
```

DiffLang decides what it means, SymEngine differentiates it, and Manifold thickens the
image into a solid. A chart's ranges are open. The picture includes their ends, so that a
full turn closes.

Not possible yet: an implicit equation such as x² + y² + z² = 1. It is a level set of a
map E³ → Real, and needs a different way of building the mesh.

## The keyboard

The Keyboard Lab's package, MathInputCore, holds the structured formula and all editing
commands. `MapNotation` adds the operators and functions, and converts to and from DiffLang
text. Keys, taps and a real keyboard send the same commands. On Vision Pro the keyboard
floats below the window.

- Two values side by side are multiplied: `2u`, `u cos(v)`.
- ÷, x² and xⁿ take what stands before the cursor. With nothing there they start empty.
- On a real keyboard, `sin`, `sqrt` or `pi` turn into the function or symbol when the last
  letter is typed. Tab goes to the next formula and Return builds.
- Deleting at the front of a box removes the structure and keeps its content.

## Hands on Vision Pro

- Pinch and drag moves or turns a model, both hands resize it. This is the system's
  `ManipulationComponent`. "Put Back" undoes it.
- A tap on a solid marks the nearest vertex and shows its curvatures. The touchable shape
  is the mesh itself, so a tap goes through the hole of a torus.
- The first touch on a volume that is not in front only brings it forward.
- A volume cuts off what leaves it. `preferredWindowClippingMargins` allows some more room.

## Mean curvature

Manifold reports κ₁ + κ₂. MorphoVu shows half of it, as Gray does. Until 2026-12-28 it
showed twice the usual value.

## Checks

`scripts/run_integration_test.sh MapEditorTests` types formulas and compares the DiffLang
text. `FormulaSolidIntegrationTests` builds every example.
