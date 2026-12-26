# Pen Fight multiplayer: game server and netcode

Status: works on one machine (server, two clients, self-tests below). **Nothing is deployed.** The container files are untested. What is missing before public play is listed at the end.

The online service (accounts, matchmaking, results) is separate: see `server/backend/README.md`.

## Quick start

| I want to | Command |
|---|---|
| Play on two phones | Main menu, LAN BATTLE, one hosts, one joins |
| Run a server on this machine | `server/run_server.sh 7777` |
| Join it with a bot playing for me | `tools/gd.sh -- --join=127.0.0.1 --auto-ready --autoplay` |
| Feel a bad connection | add `--net-lag-ms=120 --net-loss=5` to a joining client |
| See network logs in a client | add `--net-log` |
| Prove it all still works | `server/net_selftest.sh` (variants in the file header) |
| Run the unit tests | `tools/test.sh net` |

Every network number (send rate, smoothing delay, grace periods, limits) is in `res://game/net/net_settings.tres`; each field explains itself in the inspector.

## Architecture

One device is the **authority**: a phone hosting on the LAN, or this headless server. It is the only place where rules and physics run. Clients draw what they are told and send wishes. Jolt physics gives different results on different devices, so lockstep is not an option.

**One server process per match** (the standard for session games). A fleet manager starts a process, players join, the process reports the result and exits. A crash costs one match, scaling means starting processes, and no state leaks between matches. Matchmaking and accounts live in a stateless backend that never simulates anything.

| File in `game/net/` | Job |
|---|---|
| `net_session.gd` (autoload `Net`) | Connection, lobby, seats, limits, reconnect, match start |
| `net_protocol.gd` | Message names, version gate, validation (pure functions) |
| `net_match_setup.gd` | Lobby to START message to `MatchConfig`; host's rules and physics travel along |
| `match_net_host.gd` | Relays state and events, streams positions, checks commands, forfeits |
| `match_net_client.gd` | Replays all of that on one smooth timeline |
| `net_snapshot.gd`, `net_interpolator.gd` | Packed positions; smoothing buffer |
| `transport/` | ENet and WebSocket behind one small interface |
| `net_conditioner.gd` | Fake lag and loss |
| `lan_discovery.gd` | "Games on this Wi-Fi" (UDP broadcast, port 7776) |
| `lobby_screen.tscn` | LAN BATTLE screen |

| File in `server/` | Job |
|---|---|
| `server_main.tscn` | Dedicated server: lobby, headless match, report, exit |
| `serve.sh` | Turns SIGTERM into a clean goodbye |
| `result_reporter.gd` | Signed, retried result POST |
| `backend_stub.py` | Fake backend for the self-test |

## Message protocol (version 1)

Two remote calls carry everything: `_receive_reliable` (ordered, channel 1) and `_receive_unreliable` (channel 2). Each takes a type and bytes. Bytes are a Godot-encoded dictionary (objects are never decoded), except `snapshot`. `t` is the host clock in ms.

| Type | Direction | Reliable | Content |
|---|---|---|---|
| `hello` | client to host | yes | game, version, content hash, choice, token (returning), auth (ticket) |
| `welcome` | host to client | yes | seat, secret session token, lobby, `start` when returning to a match |
| `reject` | host to client | yes | reason shown to the player; cut 1 s later |
| `choose` | client to host | yes | name, pen, skin, ready, arena (seat 0 only) |
| `lobby` | host to clients | yes | arena, both seats |
| `start` | host to clients | yes | match config, seed, rules values, physics values |
| `command` | client to host | yes | `TurnCommand.to_dict()`: type, yaw, power, spin, position |
| `command_rejected` | host to client | yes | t, reason; followed by a fresh `state` |
| `state` | host to clients | yes | t, `MatchController.get_sync_state()`, seats being waited for |
| `event` | host to clients | yes | t, name and arguments of a gameplay signal (list: `MatchNetSync.RELAYED_EVENTS`) |
| `snapshot` | host to clients | no; yes at rest and on teleports | binary, below |
| `aim` | both | no | yaw, power, spin of the active player, up to 15 per second |
| `resync` | client to host | yes | "send me everything": after loading or reconnecting |
| `ping`, `pong` | both | no | clock value echoed back |
| `bye` | both | yes | leaving on purpose; `gave_up` = the hosting player walked out |

**Snapshot**: 15-byte header (flags, sequence, tick, time, counts), 27 bytes per pen, 14 per movable prop; 16-bit numbers. Sent at 30 per second while something moves, and not at all otherwise. Two pens plus four props is 125 bytes, about 4 KB/s per client before UDP overhead.

## Principles, and where they live

- **Server authority.** The sender's seat comes from its connection, never from the message. Turn, phase, finite numbers, value ranges, table position and spot are checked before a command is played.
- **Hostile until proven.** 1 KB message limit, token-bucket rate limit, allow-list of types. 40 rejected messages = kick, and mid-match a forfeit. A connection that does not introduce itself within 5 s is cut.
- **Version gate.** Same protocol version and same fingerprint of pen, arena, rules and physics files, or the join is refused with a readable reason. Prices, names and colours do not count.
- **The server clock decides.** Clients only display the timer. Remote players silently get 0.35 s extra for travel time.
- **One timeline on clients.** Positions, hits and turn changes all play 100 ms in the past, so a "BAM!" appears exactly when the pens touch. Old packets are dropped by sequence number; teleports snap.
- **Reconnecting.** On a lost connection the seat is held for 20 s and the turn timer stands still. The client retries by itself with its session token and gets a full resync. After 20 s it is a forfeit. Leaving on purpose forfeits at once.
- **AFK.** Three timed-out turns in a row lose the match (remote players only).
- **Clean shutdown.** `serve.sh` turns SIGTERM into a goodbye. A match cut short by the server has no winner.
- **Logs.** One `key=value` line per event with match id and peer. Names appear in logs; tokens, tickets and secrets never do.

**What cheating is still possible?** Clients cannot fake a result, a position or an extra turn. A bot that aims perfectly is possible, as in every aiming game. On LAN the hosting phone is trusted, so LAN results must never count for ranking or currency that matters. The skin a client claims is not checked against ownership.

## Server options

| Option | Meaning |
|---|---|
| `--port=7777` `--bind=<address>` | Where to listen |
| `--once` | Exit after one match |
| `--match-id=<id>` | One-match mode for the backend; tickets required, needs env `PENFIGHT_SERVER_SECRET` or the server refuses to start |
| `--backend-url=<url>` | Where to report the result |
| `--stop-file=<path>` | Leave cleanly when this file appears (set by `serve.sh`) |
| `--transport=ws` | WebSocket instead of ENet (clients need it too) |

Exit codes: 0 finished, 2 bad setup, 3 nobody came within 120 s.

**Join ticket** in `hello.auth` as `{player_id, seat, ticket}`: `<exp_unix>.<hex hmac_sha256(secret, "match_id|player_id|seat|exp_unix")>`. Clients set `Net.join_auth` before `Net.join()`, or pass `--player-id= --seat= --ticket=`.

**Result**: `POST <backend-url>/internal/matches/<match_id>/result`, header `X-Signature: <hex hmac_sha256(secret, raw body)>`, five attempts with growing pauses:

```json
{"winner_seat": 0, "scores": [2, 1], "rounds": 3, "duration_s": 62.4, "forfeit": false}
```

## Deploying later

1. Export a Linux dedicated-server build and build `server/Dockerfile` (untested; steps are in the file).
2. Publish one UDP port per process, for example host ports 7800-7849 to container port 7777.
3. Let something start and stop processes:

| Option | Good for |
|---|---|
| Backend's local process allocator on one VM | First closed tests |
| Agones on Kubernetes | Control, steady traffic |
| Managed fleets (GameLift and similar) | Little operations work, several regions |

**Matchmaking**: room codes first (friends, no player base needed), then a queue with a skill rating. Both exist in `server/backend`, along with their API. Flow: client asks backend, backend starts a server, both clients get `{host, port, match_id, seat, ticket}`.

**Mobile networks**: phones cannot reach each other across carrier NAT, so internet play always goes through a dedicated server, which both phones can reach. Some networks block UDP; for those run a second listener with `--transport=ws` behind a TLS load balancer and join with a `wss://` address. A relay for player-hosted games would be a third `NetTransport`.

**Cost**: measure before budgeting. Traffic is small (above). The driver is CPU, because each process runs 120 Hz physics. Record matches per core on the target machine, then: servers needed = concurrent matches / matches per core.

## Not yet implemented

- [ ] Encryption for ENet (DTLS). Tickets and session tokens travel in clear text today
- [ ] In-game UI for online matchmaking (LAN only)
- [ ] Reconnecting after the app was closed: the server accepts a valid ticket, the client has no screen for it
- [ ] Skin and pen ownership check in the game server
- [ ] Linux export preset, tested container, load test, measured matches per core
- [ ] Metrics endpoint and crash reporting (logs only)
- [ ] Automatic UDP to WebSocket fallback
- [ ] Android multicast permission and iOS multicast entitlement / local-network text for LAN discovery (typing the address does not need multicast)
- [ ] Tests on real phones and real Wi-Fi
- [ ] Security review
