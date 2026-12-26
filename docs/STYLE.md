# Pen Fight Style Guide - "INK PUNK"

One look, everywhere: models, table, backdrop, UI, VFX, popups, icons. If something on screen breaks a rule here, it is a bug.
All colours and proportions live in code at `res://assets/style/style.gd` (`Style.PINK`, `Style.box()`, `Style.pop_in()`...). Use them; never type a hex code or invent a new colour in a scene or script. Shaders take colours as uniforms set from `Style`.

## The idea
A school-desk street fight drawn by a graffiti artist with a fat marker. Loud, flat, inked, bouncy. A comic panel that moves. Toys, not objects.

## Rules

1. **Ink everything.** Every model has a thick `Style.INK` outline (inverted hull, `Style.WORLD_OUTLINE`). Every UI panel, button, bar, icon and big text has a `Style.UI_OUTLINE` ink border. Nothing floats without an outline.
2. **Flat colour, hard bands.** Two shading bands plus halftone dots in the shadow band, one hard white specular blob. Shadows shift toward purple (`Style.shade()`), never grey or black. No gradients, no PBR, no textures that look photographed, no soft glow, no bloom, no blur.
3. **Fixed palette.** INK, PAPER, PINK, CYAN, YELLOW, PURPLE, PURPLE_DEEP, ORANGE, RED, GREEN. That is all.
   - PINK = player 1. CYAN = player 2. Always, on pens' highlights, HUD, banners, trails, popups.
   - YELLOW = energy: power meter, active turn, selection, hit sparks.
   - ORANGE to RED = danger: table edge stripes, low timer, sudden death, "you will fly off" preview.
   - PURPLE / PURPLE_DEEP = backgrounds and depth so the hot colours pop.
   - PAPER = text on dark, light panels. INK = text on light.
4. **Skewed, chunky, slightly crooked.** Panels and buttons are parallelograms (`Style.UI_SKEW`), with a hard offset drop shadow down-right (`Style.UI_SHADOW`, solid INK, zero blur). Stickers, banners and popups get a random tilt up to `Style.TILT_DEG`. Corners are sharp or barely rounded. Models are fat and toy-like with exaggerated caps, clips and tips.
5. **Shouty type.** Display font, ALL CAPS, ink outline, hard shadow, for anything that is a title, button, banner or number. Body font only for descriptions. Onomatopoeia everywhere a hit happens.
6. **Snappy motion.** Things pop in with overshoot (`Style.pop_in`) and squash when pressed (`Style.press`). Nothing fades slowly or eases gently; transitions are 0.25 s or less. Idle elements wobble or bob a little. Screen transitions are ink wipes.
7. **VFX are drawn, not simulated.** Flat unshaded stars, bolts, ink splats, shock rings, speed lines in palette colours. No smoke puffs, no additive glow, no realistic sparks.
8. **Patterns for background life.** Halftone dot fields and diagonal stripes in two close palette tones (e.g. PURPLE on PURPLE_DEEP). Hazard stripes (YELLOW/INK or ORANGE/INK) mark edges and warnings.
9. **Readability first.** Pens and the table edge must be the highest-contrast things in the match. Backdrop is busy but darker and less saturated than the play surface.

## Don'ts
Default Godot grey controls. Rounded-pill "mobile app" buttons. Drop shadows with blur. Semi-transparent glass panels. Realistic wood, metal or plastic. Thin 1 px lines. Pastel or desaturated colours. Pure black or pure white.

## Checklist for any new thing
Outline? Palette-only? Skew or tilt? Hard shadow? Pops in? Player colour right? Would it fit on a sticker?

## Helpers in `Style` (use these instead of rolling your own)
| Helper | Use for |
|---|---|
| `Style.box(fill, skew, outline, shadow)` | Every panel, button and bar background |
| `Style.shout(label, size, fill, font)` | Every title, button caption, number, banner: ink outline + hard shadow sized to the text |
| `Style.text_on(fill)` | Plain body text on a coloured panel (INK on light, PAPER on dark) |
| `Style.pop_in(node, delay)` / `Style.press(node)` | Appearing / being pressed. Both centre the pivot and ignore hit-stop |
| `Style.random_tilt()` | `rotation_degrees` of stickers, banners, popups |
| `Style.player_color(i)` | Anything that belongs to P1 or P2 |
| `Style.shade(c)` | Shadow band, pressed state, second tone of a pattern |

## 3D colour fidelity
Palette colours must reach the screen unchanged: tonemapper Linear, exposure 1, no glow, fog, SSAO or colour adjustments. The lit band of a toon material shows its base colour exactly; colour uniforms are declared `source_color`. Pen skins may use any palette colour, so ownership is always shown by an outline, ring or marker in `Style.player_color()`, never by body colour alone.
