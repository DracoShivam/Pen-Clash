# Art direction review

State at the end of the first build, 2026-12-26. Rules: `docs/STYLE.md`. Values: `assets/style/style.gd`.

## Verdict per area

| Area | Verdict | Notes |
|---|---|---|
| Palette and colour script | Pass | Moved from violet / hot pink / neon cyan to "pencil case": ballpoint blue ground, pencil yellow brand, raspberry P1, aqua P2, warm paper and ink. Three value groups separate in greyscale; P1 and P2 differ by 26 lightness points |
| Pens | Pass | Distinct silhouettes, ink line plus clean player-colour halo. Needle is small on the 9 x 13 table |
| Props | Pass | Two or three hues each, flat painted details |
| Table | Pass | Flat colour, halftone, hazard border that picks ORANGE or YELLOW by contrast, one ground + accent per arena |
| Backdrop | Pass | Blue and paper only, one muted orange pencil per side, no floating decoration. Book page lines are still thin and may shimmer on a phone |
| Match HUD | Pass | Active card filled, inactive navy with a player strip; slingshot, meter, pen selector and flick finger are on-model |
| Aim helpers | Pass | Sweep lane, spin arrow and finger inked and readable on the blue, desk and green tables that were shot |
| Results overlay | Pass | YOU WIN! leads |
| Impact VFX | Pass in the feel lab | The strong popup covers the contact point for about half a second. Not captured during a live match |
| Main menu, pen select, shop, how to play | Pass | Main menu is the reference screen |
| Arena select | Pass | Mini-map uses the real hazard, emblem and prop colours |
| Settings, locker | Pass | |
| LAN lobby | Pass (first page) | The seated versus / READY page was not screenshotted |
| Sandbox, feel lab | Pass | Neutral paper buttons, one yellow hero |
| Tuning panel | Pass | Dense but readable; small type is acceptable for a tool |

## Against each STYLE rule

| Rule | Verdict |
|---|---|
| 1 Ink everything | Pass |
| 2 Flat colour, hard bands | Pass; table sheen bands removed |
| 3 Fixed palette | Pass; a search found no old hex values left in the project |
| 4 Skewed, chunky, crooked | Pass; tilt from `random_tilt()` now always rises to the right. Comic popups still tilt both ways by design |
| 5 Shouty type | Pass; some small HUD text (pen name, TURN) is near the lower limit for phones |
| 6 Snappy motion | Reviewed in code only |
| 7 Drawn VFX | Pass |
| 8 Background patterns | Pass |
| 9 Readability first | Pass |

## What the art director changed

- `assets/style/style.gd`: palette values, outline hierarchy, print-texture numbers, helpers `shout`, `text_on`, `wash`, `random_tilt`, `text_outline`, `center_pivot`; `pop_in` / `press` centre the pivot and ignore slow motion.
- `docs/STYLE.md`: colour script, 60/30/10 rule, lead colour per screen and arena, print texture, machine-made test.
- `game/core/defs`: colour defaults of SkinDef, ArenaDef, FeelConfig now point at `Style`. `icon.svg` recoloured.
- Pen halo: new `pen_outline.gdshader`, `pen_halo.gdshader`, `outline_common.gdshaderinc`; used by `pen_visual.gd`. Replaces `halo_push_back`.
- Table: removed sheen bands. Shader colour defaults updated.
- Backdrop: teal and pink scenery to blue / paper, orange pencil, floating stickers removed, floor and scenery darker.
- Arena mini-map, shock ring (no hairline at the end), feel lab buttons, devtools slider fill and FIRE! caption.
- Classic default skin is green / paper / orange instead of aqua (P2's colour); in a mirror match `App` avoids giving P2 a raspberry pen.
- "COMING SOON!" on the title screen: it is the toast `App.goto()` shows when a scene is missing. It did not appear in the later title screenshots, and the LAN and how-to-play scenes now exist. The original trigger was not reproduced, so this is a likely cause, not a confirmed one.

## Screenshots

All in `/private/tmp/claude-501/s/799064986344/scratchpad/ad/` (temporary folder, not part of the project).

| What | Before | After |
|---|---|---|
| Menus | `c1.png`, `c2.png` | `c8.png`, `c10.png`, `c11.png` |
| Match | `match.png` | `m8.png`, `m9.png`, `c12.png` |
| Greyscale check | | `m8g.png` |
| Models and table | `gallery.png` | `gal8.png` |
| Result | `m5.png` | `m10.png` |
| Impact | `lab.png` | `lab11.png` |

## Remaining visual debt, in priority order

1. Look at everything on a real phone: small HUD text, halftone size, outline weight, and the stencil halo on Android GPUs (only checked on a Mac).
2. The yellow sweep lane runs under the opponent, so a yellow pen (Bumblebee, the usual mirror-match opponent) reads poorly there. Stop the solid lane just before the opponent, or draw only its edges beyond the contact star.
3. Several unlockable skins use raspberry or aqua as the main colour. Ring and halo still show the owner, but the pen body can suggest the other player.
4. In-match impacts: check that the strong popup does not hide the pens; reduce its size or raise it if it does.
5. Fewer, fatter page lines on the backdrop books.
6. Screenshot the seated lobby page (versus cards, READY).
7. Wide spin arrow overlaps the start of the sweep lane at high power.
8. Fewer, larger mini-map pens; they are hard to read on the biggest table.
