# Game design

For designers and producers. The rules as built, and the open questions.

## In one paragraph
Two players take turns flicking pens on a desk. Knock the other pen off the table to win the round. Win two rounds to win the match. The camera sits behind and above your pen, and everything is loud, inked and exaggerated.

## Modes

| Mode | How it is won |
|---|---|
| Duel | First to two rounds. A knock-out ends the round |
| Knockout Rush | 90 seconds, 8 seconds per turn. Each knock-out scores and the pen returns after a second. Most knock-outs wins; a tie continues with growing knockback until someone leads |

The mode is chosen on the arena screen. LAN games have no mode button yet.

## A turn
You do one of two things:

| Action | How it works |
|---|---|
| **Flick** | Choose **where** on the pen to flick (tail, middle, tip), **which way** by orbiting the camera, and **how hard** by pulling back. The pen keeps its facing. A middle flick slides it flat. A flick near an end, square to the pen, spins it like a helicopter blade and costs some distance |
| **Reposition** | Pick the pen up and put it anywhere legal, facing unchanged. You must attack before doing it again |

Facing matters: a pen lying across your line sweeps a wide path, and one lying along it is a narrow spear. Most hits should be sweeps and spins. Spears are a rare speciality.

## Controls

| Action | Touch | Keyboard (testing) |
|---|---|---|
| Direction | Drag anywhere to orbit | A/D or left/right |
| Camera height | Drag up or down | W/S or up/down |
| Flick point | Drag the finger marker, on the pen or on the pen strip. It sticks to tail, middle and tip | Q/E |
| Power | Drag the pull handle down, let go to fire | Hold Space |
| Cancel a pull | Let go near the start | Let go early |
| Reposition | MOVE, drag, DROP | R, then Enter. Backspace cancels |

The flick point starts slightly towards the tip, so even a first flick spins a little. Sensitivity and pull length are fields on the input node in `game/match_view/match.tscn`.

## Match flow
1. Round intro. Players alternate who opens each round.
2. Turns, with a 20-second timer. When it runs out the pen fires a weak shot by itself.
3. The shot plays out until both pens rest.
4. A pen whose centre crosses the edge is out.
5. **Opening protection:** on the first turn of a round nobody can be knocked out. A pen that goes over is put back just inside the edge.
6. Both out: the one that went out last wins. Exactly together: the round is replayed.

A reposition is allowed on a player's very first turn. It must be at least 0.3 units from the edge and 0.8 from the other pen.

## What keeps matches moving

| Measure | Does |
|---|---|
| Bonus knockback | Hits shove far harder than real physics |
| Minimum separation speed | Pens always leave a hit moving apart |
| Un-stick nudge | Pens resting too close are pushed apart before the next turn |
| Reposition | A way out of any bad spot |
| Turn timer | No endless thinking |
| Opening protection | Rounds cannot end on the first shot |
| Sudden death | From turn 10, knockback grows 15% per turn, up to 3x |

**Gap:** nothing forces contact. Two passive players can still go on forever.

## Pens
Roles are the intention; win rates are measured.

| Pen | Role | Meant to beat | Meant to fear | Bot win rate |
|---|---|---|---|---|
| Classic | Balanced | Nothing in particular | Specialists used well | 42% |
| Big Chonk | Tank: heavy, slow, barely spins | Light pens | Being nudged near an edge | 62% |
| Needle | Speedster: fastest, spins like a top | Slow pens | Any solid hit | 36% |
| Lancer | Piercer: huge end-first bonus | Pens it can line up on | Side-on fights | 44% |
| Bouncer | Trickster: keeps speed, bounces off props | Arenas with walls | Open tables | 57% |
| Spinner | Sweeper: most spin, long reach | Pens near an edge | Heavy pens | 59% |

Win rates come from 720 bot matches across all five tables (2026-12-26, 11:54), before the next tuning round. Healthy is 45 to 55%. **Big Chonk, Spinner and Bouncer are too strong; Needle is far too weak.** The latest report is `tools/sim/results/summary.md`.

The pace in that run was healthy: 5.7 to 8.5 turns per round, 2 to 7% of pens knocking themselves off, the first shooter winning 44 to 52% of rounds, and no stalled matches. Bots flicked near an end 73 to 83% of the time, so spinning hits are the norm.

## Arenas

| Arena | Shape | Character |
|---|---|---|
| Homeroom Desk | 7 x 10 | One bolted book near the middle |
| The Coaster | Round, 9.5 | Slippery, no cover |
| Clutterbomb | 7.5 x 10.5 | Five loose props to use as cover or ammunition |
| The Plank | 4 x 12 | Narrow and sticky; sideways is deadly |
| Big League | 9 x 13 | Ruler rails and a central cup for bank shots |

Pens start diagonally, neither side-on nor end-on, so the first flick is a real choice. All arenas are free today.

## Bots

| Bot | Name | Aim error | Style |
|---|---|---|---|
| easy | Doodler | up to 12 degrees | Reckless, rarely repositions |
| normal | Scribbler | up to 5 degrees | Sensible |
| hard | Inkslinger | up to 1.5 degrees | Careful, repositions often |

A bot tries many shots, estimates each result and picks the best. If none is good enough it may reposition.

## Open questions
1. What ends a passive match: a turn limit, or a shrinking table?
2. Is a reposition on turn one good for the second player, or does it cancel the opening?
3. Is the "How to play" screen enough, or does spin need an interactive tutorial?
4. Player 1 opens rounds 1 and 3. Bots show no seat advantage (44 to 52%); does that hold for people?
5. Should repeated timeouts lose the round in pass-and-play?
6. Should paid or grindable pens be sidegrades only? See [monetization](monetization-and-liveops.md).
