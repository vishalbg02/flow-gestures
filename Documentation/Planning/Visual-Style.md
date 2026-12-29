# FLOW visual style

FLOW looks like its mark made from cut paper: flat pieces of solid color, hard folds and one slanted cut. The code lives in [Ink.swift](../../Sources/Flow/Ink.swift) and [Kit.swift](../../Sources/Flow/Kit.swift).

## Rules

- No gradients, glows, blur, glass or colored shadows. Depth comes from overlap and flat steps of color. Only panels that float over other apps may have a plain neutral shadow.
- Surfaces are warm paper in light mode and graphite in dark mode. The ribbon supplies the only blue.
- Brightness and keyboard light use the warm pieces. Everything else uses the blue ones.
- A level is a `RibbonLevel`: solid pieces laid end to end, each with the slanted cut.
- Buttons, switches, tabs and selected rows use the `Cut` shape through `PrimaryButton`, `QuietButton`, `CutToggle` and `CutTabs`.
- `Ink.title` is for page titles and large numbers only.
- Motion uses the three animations in `Ink` and stops when Reduce Motion is on. Nothing animates while idle.
- Text needs at least 4.5:1 contrast in both modes. Every drawn control keeps its native accessibility representation.

The app icon keeps the original artwork in `Design/Brand`. Inside the app and in the menu bar, `FlowMark` draws the same paths in flat pieces.
