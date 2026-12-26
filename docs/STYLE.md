# Pen Fight Style Guide - "INK PUNK"

One look, everywhere: models, table, backdrop, UI, VFX, popups, icons. If something on screen breaks a rule here, it is a bug.
All colours and proportions live in code at `res://assets/style/style.gd` (`Style.PINK`, `Style.box()`, `Style.pop_in()`...). Use them; never type a hex code or invent a new colour in a scene or script. Shaders take colours as uniforms set from `Style`.

## The idea
A school-desk street fight drawn by a graffiti artist with a fat marker. Loud, flat, inked, bouncy. A comic panel that moves. Toys, not objects.

## Rules

1. **Ink everything.** Every model has a thick `Style.INK` outline (inverted hull, `Style.WORLD_OUTLINE`). Every UI panel, button, bar, icon and big text has a `Style.UI_OUTLINE` ink border. Nothing floats without an outline.
2. **Flat colour, hard bands.** Two shading bands plus halftone dots in the shadow band, one hard white specular blob. Shadows shift toward navy ink (`Style.shade()`), never grey or black. No gradients, no PBR, no textures that look photographed, no soft glow, no bloom, no blur.
3. **Fixed palette.** INK, PAPER, PINK, CYAN, YELLOW, PURPLE, PURPLE_DEEP, ORANGE, RED, GREEN. That is all.
   - PINK = player 1. CYAN = player 2. Always, on pens' highlights, HUD, banners, trails, popups.
   - YELLOW = energy: power meter, active turn, selection, hit sparks.
   - ORANGE to RED = danger: table edge stripes, low timer, sudden death, "you will fly off" preview.
   - PURPLE / PURPLE_DEEP = ballpoint blue and navy: calm backgrounds and depth so the hot colours pop.
   - PAPER = text on dark, light panels. INK = text on light.
4. **Skewed, chunky, slightly crooked.** Panels and buttons are parallelograms (`Style.UI_SKEW`), with a hard offset drop shadow down-right (`Style.UI_SHADOW`, solid INK, zero blur). Stickers, banners and popups get a tilt from `Style.random_tilt()`: always rising to the right. Corners are sharp or barely rounded. Models are fat and toy-like with exaggerated caps, clips and tips.
5. **Shouty type.** Display font, ALL CAPS, ink outline, hard shadow, for anything that is a title, button, banner or number. Body font only for descriptions. Onomatopoeia everywhere a hit happens.
6. **Snappy motion.** Things pop in with overshoot (`Style.pop_in`) and squash when pressed (`Style.press`). Nothing fades slowly or eases gently; transitions are 0.25 s or less. Idle elements wobble or bob a little. Screen transitions are ink wipes.
7. **VFX are drawn, not simulated.** Flat unshaded stars, bolts, ink splats, shock rings, speed lines in palette colours. No smoke puffs, no additive glow, no realistic sparks.
8. **Patterns for background life.** Halftone dot fields and diagonal stripes in two close palette tones (e.g. PURPLE on PURPLE_DEEP). Hazard stripes (YELLOW/INK or ORANGE/INK) mark edges and warnings.
9. **Readability first.** Pens and the table edge must be the highest-contrast things in the match. Backdrop is busy but darker and less saturated than the play surface.

## Don'ts
Default Godot grey controls. Rounded-pill "mobile app" buttons. Drop shadows with blur. Semi-transparent glass panels. Realistic wood, metal or plastic. Thin 1 px lines. Pastel or desaturated colours. Pure black or pure white.

## Checklist for any new thing
Outline? Palette-only? Skew or tilt? Hard shadow? Pops in? Player colour right? Would it fit on a sticker?

## Colour script

**Idea: a pencil case, printed badly on cheap paper.** Every colour is a real thing on a school desk: ballpoint blue, correction-pen raspberry, eraser aqua, pencil yellow, exercise-book paper, highlighter-cap orange, red pen, chalkboard green. Slightly off-primary, warm ink, warm paper. It must never drift back to violet + hot pink + neon cyan: that is the stock "synthwave" look and reads as machine-made.

### Values first
Squint or convert to greyscale: three groups must separate.
| Group | Tokens (lightness) | Job |
|---|---|---|
| Dark | INK 11, PURPLE_DEEP 19 | Lines, shadows, depth |
| Mid | PURPLE 37, RED 48, PINK 51, ORANGE 65 | Grounds, P1, danger |
| Light | GREEN 72, CYAN 77, YELLOW 82, PAPER 94 | P2, energy, text, tables |

Neighbouring shapes either differ by 25+ lightness or have an INK line between them. PAPER text goes on dark/mid fills, INK text on light fills (`Style.text_on`).

### 60 / 30 / 10
60% calm ground (PURPLE family, or the washed table), 30% secondary (PAPER, PURPLE_DEEP panels), 10% hot (YELLOW, player colour, ORANGE/RED). At most THREE hues plus ink and paper in any one screen region. Exactly one hero per screen is hot and big; everything else steps back. If two things shout, one is wrong.

### Who leads each screen
| Screen | Ground | Secondary | The one hot thing |
|---|---|---|---|
| Main menu | PURPLE | PAPER, PURPLE_DEEP buttons | YELLOW: logo and VS BOT |
| Pen select, locker | PURPLE | PURPLE_DEEP card | The pen itself; PICK! in YELLOW |
| Arena select | PURPLE | PURPLE_DEEP card | The table; FIGHT! in YELLOW |
| Shop | PURPLE | PURPLE_DEEP rows | ORANGE price tags only |
| Settings, lobby | PURPLE | PAPER / PURPLE_DEEP | YELLOW knobs; player colours in the lobby |
| Match HUD | the table | PURPLE_DEEP chips | Active player's card; YELLOW meter |
| Impact | INK + PAPER | none | attacker's colour in the word |
| Results | winner's colour | PAPER | YELLOW coins / REMATCH |

### Arenas: one ground + one accent each
Tables are the biggest area on screen, so they are WASHED (`Style.wash`), never full-strength colour. Hazard stripes are ORANGE/INK, or YELLOW/INK when the table shader finds that stands out better (blue tables).
| Arena | Ground | Accent | Reads as |
|---|---|---|---|
| desk_classic | ORANGE washed 50% | PURPLE | warm school desk |
| coaster | GREEN washed 35% | PAPER | cutting mat |
| clutter | PAPER | PURPLE | open exercise book |
| the_plank | YELLOW washed 35% | RED | wooden ruler |
| big_league | PURPLE | YELLOW | chalkboard final |

### Player colours on any ground
P1 raspberry is always the darker one, P2 aqua the lighter one, so they differ in greyscale and for colour-blind players. In the world they appear only with an INK border (ring, trail, arc). No arena uses PINK or CYAN as ground or accent, and no neutral button is PINK or CYAN inside a match.

## Print texture (numbers in `Style`)
- One halftone screen: `HALFTONE_FINE` on models, `HALFTONE_COARSE` on backgrounds, both at `HALFTONE_ANGLE_DEG`. No third size.
- One stripe direction: "/" at `STRIPE_ANGLE_DEG`. Hazard stripes on a table edge follow the edge.
- Pens carry two lines: INK (`pen_outline.gdshader`) and outside it a halo in the player colour, or YELLOW when active (`pen_halo.gdshader`). The stencil buffer keeps the halo off the pen itself.
- Outline hierarchy: `OUTLINE_HERO` (one hero per screen) > `OUTLINE_NORMAL` > `OUTLINE_SMALL` (parts inside a panel).
- Tilt: everything rises to the right. Only P2's half of a versus layout mirrors it. Text in lists and settings is straight.

## "Does this look machine-made?" test
Fail the screen if: every element is equally saturated; more than three hues fight in one area; everything has the same size, spacing and outline; decoration has no reason (random stars, sparkles, swooshes); anything glows or fades in a gradient; the palette could belong to any other game. Pass if one thing clearly leads, there is empty calm space, and every object could have come out of a pencil case.

## Helpers in `Style` (use these instead of rolling your own)
| Helper | Use for |
|---|---|
| `Style.box(fill, skew, outline, shadow)` | Every panel, button and bar background |
| `Style.shout(label, size, fill, font)` | Every title, button caption, number, banner: ink outline + hard shadow sized to the text |
| `Style.text_on(fill)` | Plain body text on a coloured panel (INK on light, PAPER on dark) |
| `Style.pop_in(node, delay)` / `Style.press(node)` | Appearing / being pressed. Both centre the pivot and ignore hit-stop |
| `Style.random_tilt()` | `rotation_degrees` of stickers, banners, popups |
| `Style.player_color(i)` | Anything that belongs to P1 or P2 |
| `Style.wash(c, amount)` | Big calm areas: table tops, large panels |
| `Style.shade(c)` | Shadow band, pressed state, second tone of a pattern |

## 3D colour fidelity
Palette colours must reach the screen unchanged: tonemapper Linear, exposure 1, no glow, fog, SSAO or colour adjustments. The lit band of a toon material shows its base colour exactly; colour uniforms are declared `source_color`. Pen skins may use any palette colour, so ownership is always shown by an outline, ring or marker in `Style.player_color()`, never by body colour alone.
