# Web build

The game runs in a browser. This page covers building it, what was checked, and what is still open. **Nothing has been uploaded anywhere.**

## Build and play it

```
tools/export_web.sh            # release build into build/web/ (git-ignored)
tools/export_web.sh --serve    # build, then play at http://127.0.0.1:8060
tools/export_web.sh --debug    # debug build with the F1 tuning panel
```

Opening `index.html` by double-click does not work; it must come from a web server. `--serve` is reachable from this computer only.

Size on 2026-12-26: `index.wasm` (the engine) 32.0 MB, `index.pck` (the whole game) 2.2 MB, about 11 MB in total when gzipped. Sounds are already compressed on import (38 files, QOA), so re-encoding them would save little; the engine is the bulk.

## What differs from the phone build

| Topic | Web |
|---|---|
| Renderer | Compatibility (WebGL 2). This is Godot's own default for web (`rendering/renderer/rendering_method.web`); phones and desktop stay on Mobile |
| Threads | Off (`variant/thread_support=false`), so the host needs no special headers |
| Screen | Portrait. A wide window gets black bars at the sides, a taller one shows more (`window/stretch/aspect.web`) |
| LAN BATTLE | Button hidden: browsers cannot host or use UDP |
| Leaving the game | Back on the main menu does nothing: a browser game cannot close itself |
| Sound | Starts on the first tap or key (browser rule). Bus effects do not run, so there is no limiter; the Master volume is lowered instead (`WEB_HEADROOM_DB` in `audio_director.gd`) |
| Vibration | Left to the browser; ignored where it has none |
| Save | `user://save.json` lives in the browser's own storage. Clearing site data deletes it |

## Writing shaders that match on both renderers

The Compatibility renderer hands shaders sRGB colours where Mobile hands them linear ones, and it adds a shadow-casting sun in a second pass. Plain light maths therefore gives wrong colours.

- `toon_common.gdshaderinc` handles this behind `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY`. End `fragment()` with `TOON_SURFACE(colour)` as usual.
- Mix two palette colours by a part amount with `mix_tones(a, b, amount)`, not `mix()`. Masks that are 0 or 1 can use `mix()`.
- Toon materials need a `DirectionalLight3D` in the scene. Without one they are black on web.

Compare the two looks without a browser:

```
tools/gd.sh --rendering-method gl_compatibility res://assets/gallery.tscn -- --shot=/tmp/web.png
tools/gd.sh res://assets/gallery.tscn -- --shot=/tmp/mobile.png
```

## What was checked (2026-12-26)

- **Colours:** a toon test surface gives the same lit and shadow colour under both renderers (within 1/255). The asset gallery under Mobile was pixel-identical before and after the shader change.
- **Desktop, web renderer:** gallery, main menu, match and impact effects compared by eye with Mobile.
- **Chrome 159, headless, WebGL 2 on an Apple M4 Pro:** loads; menu, pen select, shop and settings open; a bot match plays past a knockout; a mouse-drag flick works; a changed setting survives a page reload; sound is silent before the first click and plays after it.
- **Cost:** 60 fps in a bot match, main thread about 11% busy, about 30% with Chrome's 4x CPU slowdown. That includes the 120 Hz physics. The slowdown does not slow the graphics chip, so it does not stand in for a real phone.

## Known gaps

- Not tested: Firefox (its headless mode would not start here), Safari, any real phone browser, touch input, a real upload.
- In most Chrome test runs the audio worklet files failed to load ("Network error", then "Failed to create PositionWorklet" in the console on each sound). Sound output was still measured. The cause is unknown; retrying the load did not help. Listen to a build in a normal browser before release.
- The first seconds can stutter while the browser compiles shaders (one frame of about 1.1 s was seen with two browsers running).
- Mixed colours in `floor.gdshader` and `sky_shelf.gdshader` still use `mix()`, so the dark background tones are very slightly different.
- No online play in the browser. `WebSocketTransport` exists, but there is no web lobby and no public server.

## itch.io settings for later

> **Not done. Uploading requires the owner's go-ahead.**

1. Zip the *contents* of `build/web/` so `index.html` is at the top level.
2. Kind of project: HTML. Tick "This file will be played in the browser".
3. Viewport 450 x 800. Turn on the fullscreen button and "Mobile friendly", portrait.
4. Leave "SharedArrayBuffer support" off; this build does not need it.
5. Keep the page a draft or restricted until it has been tried on a real phone.
