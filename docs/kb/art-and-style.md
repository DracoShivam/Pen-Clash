# Art and style

For artists. The binding rules are in [STYLE.md](../STYLE.md); the art director's verdicts are in [art-direction-review.md](art-direction-review.md).

## INK PUNK in five lines
1. Thick ink outlines on everything.
2. Flat colour, two hard shading bands, halftone dots in the shadow.
3. Ten palette colours and no others, taken from a school pencil case. (`PURPLE` is ballpoint blue and `PURPLE_DEEP` is navy.) Pink is player 1, cyan is player 2.
4. Skewed panels, hard shadows, slight tilts.
5. Things pop in fast and never fade slowly.

Colours, outline widths, skew and motion live in `assets/style/style.gd`. Never type a colour into a scene or script.

## Pipeline

```mermaid
flowchart LR
  A[Python script in tools/blender] --> B[.glb in assets/models]
  B --> C[Scene in assets/pens or assets/props]
  C --> D[Pen or arena file in data]
```

There are no hand-saved Blender files, renders or textures. Step-by-step recipes for a new pen or prop, the axes, sizes and import settings: [tools/blender/README.md](../../tools/blender/README.md).

## Skins and masks
Models are painted with masks, not colours. A skin decides what each mask becomes.

| Painted | Becomes |
|---|---|
| Red | Primary: main body |
| Green | Secondary: caps, grips |
| Blue | Accent: small details |
| Black | Ink trim |
| White | Paper trim |

One model therefore supports any number of skins. An optional `pattern` image is laid over the primary colour.

## Shaders

| File | Use |
|---|---|
| `toon.gdshader` | One-colour toon objects |
| `pen_toon.gdshader` | Masked models: pens, props, scenery |
| `outline.gdshader` | The ink outline of props and scenery |
| `pen_outline.gdshader`, `pen_halo.gdshader` | The pen's ink line, and outside it the owner's colour (yellow when active) |
| `table.gdshader` | Table top with hazard border and emblem |

## Look at your work
`assets/gallery.tscn` (F6) shows every pen and prop. Save a picture with:
`tools/gd.sh res://assets/gallery.tscn -- --shot=/tmp/pen.png --focus=tank --view=player`

## Visual effects
They live in `game/feel/vfx/`: popup words, sticker bursts, shock rings, trails, speed lines, the impact frame and the ring-out banner. They are drawn shapes in palette colours. Do not use smoke, glow or additive blending.

## UI kit
- Shared theme: `assets/ui/theme.tres`, generated from `Style`. Do not edit it by hand. Change `game/ui/theme_builder.gd`, then run `tools/gd.sh --headless --script res://game/ui/theme_builder.gd`. Run it after any colour change in `Style` too.
- Reusable widgets: `game/ui/widgets/`. Match HUD parts: `game/match_view/hud/`.
- Code helpers: `Style.box()` for panels, `Style.shout()` for big text, `Style.pop_in()` and `Style.press()` for motion.
- Fonts: Bangers for display, Kanit for body. Both use the open OFL licence, stored beside them.
