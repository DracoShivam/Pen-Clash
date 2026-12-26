# Pen Fight

A loud, arcadey 1v1 pen duel for phones, in portrait. Flick your pen, knock the other one off the desk. Built with Godot 4.8.

**Start here**

| You are | Read |
|---|---|
| Engineer | [Quickstart](docs/QUICKSTART.md), then the [codebase tour](docs/CODEBASE.md) |
| Game designer | [Designer guide](docs/DESIGNER_GUIDE.md) |
| Project owner | [Handoff: what exists, what was verified, what is open](docs/HANDOFF.md) |
| Anyone else | [Knowledge base](docs/kb/README.md) |

Modes: versus bot, pass and play, and LAN. Two rule sets: Duel and Knockout Rush. A dedicated game server and a backend exist in `server/` but are not deployed, and the game is not connected to the backend yet.

## Run it
1. Install Godot 4.8.
2. Tell the scripts where it is: `export GODOT_BIN=/path/to/Godot` (on a Mac, the file inside `Godot.app/Contents/MacOS/`).
3. First time only: `tools/import.sh`
4. Open the project in Godot and press F5, or jump into a match: `tools/play.sh desk_classic tank needle bot`

| Task | Command |
|---|---|
| Tests | `tools/test.sh` |
| Check designer data | `tools/validate.sh` |
| Balance report | `tools/sim.sh` |
| New pen | `tools/new_pen.sh my_pen classic` |

Press F1 in a match to tune it live.

## Where things are

| Folder | Contents |
|---|---|
| `data/` | Pens, arenas, skins, rules, feel: everything designers edit |
| `game/` | The game |
| `assets/` | Models, shaders, audio, fonts |
| `tools/`, `addons/` | Designer and build tools |
| `server/` | Dedicated game server and backend |
| `docs/` | Documentation |
