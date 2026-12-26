# Multiplayer and server

For engineers and producers. Nothing here is deployed; nothing contacts the internet.

## What works where

| Mode | State |
|---|---|
| Vs bot, pass and play | In the game |
| LAN battle | Code complete for host, join, lobby, reconnect. See [testing](testing.md) for what was verified |
| Dedicated game server | Runs locally from source |
| Backend service | Runs locally. Code and tests in `server/backend/` |
| Online play from the app | **Not connected.** A client class exists in `game/backend/`, but nothing in the game uses it |

## Model
One device is the authority: the host phone on LAN, or the dedicated server. It simulates physics. Clients send wishes and show results.

```mermaid
sequenceDiagram
  participant C as Client
  participant H as Host
  C->>H: hello (version, data fingerprint)
  H->>C: welcome (seat, return token)
  C->>H: choose (pen, skin, ready)
  H->>C: start (setup, seed, host's rules and physics)
  C->>H: command (flick or reposition)
  H->>H: check seat, turn, values
  H->>C: events, state, 30 position updates per second
  Note over C: shows the match about 100 ms in the past
```

Seats: host is player 1 and the client player 2. On a dedicated server both are remote.

## Protections built in
- Version and game-data fingerprint must match.
- The sender's seat comes from the connection, never from the message.
- Size limit, rate limit, type and range checks; repeat offenders are kicked.
- Only plain data is decoded, never objects.
- A dropped player has 20 seconds to return with a secret token.
- Three missed turns in a row, or leaving, is a forfeit.
- With a backend, joining needs a signed ticket for that match and seat.

All timings and limits are fields in `game/net/net_settings.tres`.

## Messages
Defined in `game/net/net_protocol.gd`. Full table with contents: [server/README.md](../../server/README.md).

| Direction | Messages |
|---|---|
| Client to host | `hello`, `choose`, `command`, `aim`, `resync` |
| Host to client | `welcome`, `reject`, `lobby`, `start`, `state`, `event`, `snapshot`, `command_rejected`, `aim` |
| Both | `ping`, `pong`, `bye` |

Raise `NetProtocol.VERSION` whenever messages or match logic change.

## Run it locally

| Task | Command |
|---|---|
| Dedicated server | `server/run_server.sh 7777` |
| Whole proof: server and two bot clients | `server/net_selftest.sh` |
| The same on a bad connection | `server/net_selftest.sh --net-lag-ms=120` |
| The same with a dropped player | `DROP=6 server/net_selftest.sh` |

## Backend (`server/backend/`)
Full reference, diagrams and go-live list: [server/backend/README.md](../../server/backend/README.md). Start it with `server/backend/run.sh dev`; test it with `run.sh test` and `run.sh e2e`.

FastAPI and SQLAlchemy. SQLite for development; production requires Postgres and refuses to start with development secrets.

| Area | What exists |
|---|---|
| Accounts | Guest login, rotating refresh tokens. Google and Apple linking return "not implemented" |
| Economy | Wallet, append-only ledger, purchases priced by the server, safe retries |
| Matchmaking | Six-character room codes; ranked queue whose rating window widens with time |
| Matches | Starts a game server, issues tickets, accepts one signed result, pays rewards, updates Elo |
| Live config | Versioned overrides with experiments |
| Operations | Health checks, metrics, rate limits |

Prices come from `catalog.json`, produced from `data/` by `server/backend/run.sh catalog` (`run.sh dev` does it too). Run it after changing prices, or the server will sell at old ones.

## Path to online
1. Wire `BackendClient` into the game: login, wallet, matchmaking, catalog. Steps: [game/backend/README.md](../../game/backend/README.md).
2. Verified loadouts: today the game server accepts any pen or skin a client names.
3. Encryption for game traffic (DTLS), since tickets travel in the clear.
4. A signing secret per match. Today all game servers share one, and the result signature does not cover the match id.
5. Real server fleet. The local allocator only suits one machine.
6. WebSocket or relay route for networks that block UDP. The game and server accept `--transport=ws`; there is no automatic fallback yet.
7. Account linking, moderation of player names, abuse reporting.
8. Load test, region choice, cost estimate.
