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
| Results overlay | Pass | Headline, winner's pen on a boiling burst, score |
| Impact VFX | Pass | Checked frame by frame in recorded bot matches: the popup floats above the hit, pens stay visible |
| Cosmetics (trails, hit effects, idle, K.O., win) | Pass | Four hit effects shot in the feel lab; two trails, two K.O. effects and one win pose seen in recorded matches. The other items were not viewed |
| Main menu, pen select, shop, how to play | Pass | Main menu is the reference screen |
| Arena select | Pass | Mini-map uses the real hazard, emblem and prop colours |
| Settings, locker | Pass | |
| LAN lobby | Pass | Both pages shot; the second seat was filled by a test script, not a real second phone |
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

### Second pass (12:06 to 12:20)

- Sweep lane is navy with paper chevrons, so any pen reads on it; YELLOW is kept for power, RED for leaving the table.
- New `InkBurst` widget: a starburst that flips between a few drawings, like hand animation. Used on the title, pen card and result screens.
- Title: the hero pen shoots in with overshoot. Result: the winner's pen in 3D; long winner names break onto two lines.
- Stickers shrink when they get close to the camera, so K.O. confetti no longer fills the screen.
- Pen previews frame the barrel's thickness too, so short stages no longer cut off the ends.
- Lobby: neutral arrows, YELLOW READY. Locker: cosmetic tiles are no longer cut at the left edge.
- Aspect ratios 9:16 and 9:20 checked for title, pen select, match HUD and result: nothing clipped. Notches were not simulated.

After screenshots: `c15.png` (lane), `c16.png` (title, pen select, lobby), `c17.png` and `c18.png` (aspect ratios, result), `c23.png` (final locker and title), `c20.png` and `c21.png` (cosmetics, shop, mode picker), `ov2.png` (whole match).

## Remaining visual debt, in priority order

1. Look at everything on a real phone: small HUD text, halftone size, outline weight, notches, and the stencil halo on Android GPUs (only checked on a Mac).
2. Web build: the pen halo uses the stencil buffer; check it in the Compatibility renderer. A windowed attempt with that renderer produced no screenshot in time, so it is unverified.
3. Several unlockable skins use raspberry or aqua as the main colour. Ring and halo still show the owner, but the pen body can suggest the other player.
4. View the remaining cosmetics in a match.
5. Fewer, fatter page lines on the backdrop books.
6. Wide spin arrow touches the start of the sweep lane at high power.
7. Larger pens on the arena mini-map.
