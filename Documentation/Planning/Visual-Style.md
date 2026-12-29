# FLOW visual style

FLOW is built from the ribbon in its mark: flat pieces of solid color that meet along one slanted cut. The code lives in [Ink.swift](../../Sources/Flow/Ink.swift), [Block.swift](../../Sources/Flow/Block.swift) and [Kit.swift](../../Sources/Flow/Kit.swift).

## Color

- The logo's blues do nearly all the work: `fold`, `indigo`, `blue`, `azure` and `cyan`. `action` is the fill behind white button text.
- Gold is the only other color. It sits opposite the logo blue and is kept for brightness, keyboard light and notes that need attention.
- Every neutral carries some of the logo blue. Do not add plain gray, black or beige surfaces.
- Only the trackpad edge you selected is in color. The others share one quiet tint.
- No gradients, glows, blur or glass. Only panels that float over other apps may have a plain neutral shadow.

## Shape

- The sidebar and the Learn page are the inside of the fold. The selected page is a slip of the page's own color that runs into it.
- Blocks side by side share one slanted `Seam`. Sheets have one sharp corner at the top right.
- A level is a whole `LevelBlock`. Its fill is the level, you can drag anywhere on it, and text changes color at the cut. Pieces lie side by side and never overlap, which keeps edges clean.
- A level that is waiting for you to lift is a plain slip with a colored tip.
- Buttons, switches, tabs and selected rows use the `Cut` shape.

## Words and motion

- Each page says what it is for under its title. Movements are numbered steps in a `StepList`.
- `Ink.title` is for titles and large numbers only.
- Motion uses the animations in `Ink` and stops when Reduce Motion is on. Nothing animates while idle.
- Text needs at least 4.5:1 contrast in both modes. Every drawn control keeps its native accessibility representation.

The app icon keeps the original artwork in `Design/Brand`. Inside the app and in the menu bar, `FlowMark` draws the same paths in flat pieces.
