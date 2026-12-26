# Pen Fight backend

The online service for accounts, economy, matchmaking, match results, leaderboards and live tuning. It never simulates gameplay: that is the game server's job (`server/README.md`).

Status: complete and tested on one machine. Nothing has been deployed. What is missing before launch is listed at the end.

## Run it

```bash
cd server/backend
./run.sh setup     # once: creates .venv, installs pinned packages
./run.sh dev       # http://127.0.0.1:8000/docs  (SQLite, real local game servers)
./run.sh test      # test suite
./run.sh e2e       # one real match: backend + Godot server + two Godot bot clients
./run.sh catalog   # regenerate catalog.json after changing prices in res://data
```

Settings are environment variables; see `.env.example` and `app/config.py`. By default everything listens on 127.0.0.1 only.

To run the tests on Postgres, point them at an empty throwaway database (its tables are dropped before every test):

```bash
TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:5432/scratch ./run.sh test
```

`docker-compose.yml` starts the backend plus Postgres for local use, with the fake allocator.

## Architecture

```mermaid
flowchart LR
  subgraph Phone
    C[Godot client]
  end
  subgraph Backend["Backend (stateless, N copies)"]
    API[FastAPI app]
  end
  DB[(Postgres)]
  subgraph Fleet["Game-server fleet"]
    G1[Godot --server<br/>match A]
    G2[Godot --server<br/>match B]
  end
  Stores[Google Play / App Store]
  C -- "HTTPS + JWT" --> API
  C -- "ENet UDP + join ticket" --> G1
  API --> DB
  API -- "allocate / release" --> Fleet
  G1 -- "signed match result" --> API
  API -. "validate receipt (stub)" .-> Stores
```

| Folder | Holds |
|---|---|
| `app/api/` | Thin routers: parse, call a service, return |
| `app/services/` | All rules. No HTTP in here except `ApiError` status codes |
| `app/container.py` | Builds every long-lived object; swap implementations here |
| `app/services/allocation.py` | `GameServerAllocator`: local processes, fake, Agones and GameLift stubs |
| `app/services/iap.py` | `ReceiptValidator`: fake, Google Play and App Store stubs |
| `tools/export_catalog.py` | Game data to `catalog.json` |

## Flows

### Login
```mermaid
sequenceDiagram
  participant C as Client
  participant B as Backend
  C->>B: POST /v1/auth/guest {device_id}
  B-->>C: access token (15 min) + refresh token (30 days)
  Note over C,B: later, after a 401
  C->>B: POST /v1/auth/refresh {refresh_token}
  B-->>C: new pair; the old refresh token is dead
  Note over B: an old refresh token used again revokes the whole session
```

### Quick match
```mermaid
sequenceDiagram
  participant A as Player A
  participant B as Player B
  participant S as Backend
  participant G as Game server
  A->>S: POST /v1/matchmaking/tickets {region}
  S-->>A: queued
  B->>S: POST /v1/matchmaking/tickets {region}
  S->>G: start (match id, port, secret)
  S-->>B: matched, allocation {host, port, match_id, seat, ticket}
  A->>S: GET /v1/matchmaking/tickets/{id} (every second)
  S-->>A: matched, allocation
  A->>G: join with player id, seat, ticket
  B->>G: join with player id, seat, ticket
```
The accepted rating gap starts at 100 and grows by 10 per second up to 800; whoever waited longer decides. Polling is also the heartbeat: a ticket not polled for 15 seconds is skipped. If no server is free both players stay queued. Polling is enough for launch; the same response body can later be pushed over a WebSocket.

### Private room
```mermaid
sequenceDiagram
  participant H as Host
  participant F as Friend
  participant S as Backend
  H->>S: POST /v1/rooms
  S-->>H: code "K7PXQ2"
  F->>S: POST /v1/rooms/K7PXQ2/join
  H->>S: POST .../ready
  F->>S: POST .../ready
  S-->>F: allocation (seat 1)
  H->>S: GET /v1/rooms/K7PXQ2
  S-->>H: allocation (seat 0)
```
Room matches pay coins but do not change ratings, so friends cannot trade wins.

### Match result
```mermaid
sequenceDiagram
  participant G as Game server
  participant S as Backend
  G->>S: POST /internal/matches/{id}/result + X-Signature
  S->>S: check signature, lock match, then in one transaction:<br/>stats, Elo, coins + ledger, match finished
  S-->>G: 200 {coins_awarded, ratings}
  S->>G: stopped after a grace period, port reused
```
- Sending the same result again returns the first answer with `duplicate: true`. A different result for a finished match gets 409.
- Winner: `coins_win`; loser or draw: `coins_loss`; both plus `coins_per_ring_out` x own score. A player who forfeits gets nothing.
- A server that dies or overruns closes its match as `abandoned`: nobody gains or loses anything.
- `GET /v1/matches/current` gives a player a fresh ticket to rejoin a running match.

### Purchase
```mermaid
sequenceDiagram
  participant C as Client
  participant S as Backend
  C->>S: POST /v1/store/purchase {item_id, currency} + Idempotency-Key
  S->>S: one transaction: claim key, price from catalog,<br/>take money if the balance allows, ledger row, grant item
  S-->>C: 200 {price, wallet}
  Note over C,S: a retry with the same key gets the same answer, charged once
```

## Contract with the game server

**Join ticket**: `<exp_unix>.<hex hmac_sha256(secret, "match_id|player_id|seat|exp_unix")>`

**Result signature**: header `X-Signature: <hex hmac_sha256(secret, raw request body)>`

The secret reaches the game server in the environment variable `PENFIGHT_SERVER_SECRET`, never on the command line.

Test vector (checked by `tests/test_platform.py` and `res://tests/test_backend_client.gd`):

| Input | Value |
|---|---|
| secret | `penfight-test-secret` |
| match_id, player_id, seat, exp_unix | `match-0001`, `player-0001`, `0`, `1893456000` |
| signed text | `match-0001\|player-0001\|0\|1893456000` (plain pipes) |
| ticket | `1893456000.9783327beb83c74a52f192601fbcfb091b5ffd741dcca1012f8bd73667ff302a` |

## Data model

| Table | Purpose |
|---|---|
| `players`, `player_stats` | Account (hashed device id), rating and counters |
| `refresh_tokens` | Hashes only, grouped by login session |
| `wallets` | Current balances; the database itself refuses negatives |
| `ledger` | Append-only: every balance change with reason, reference and resulting balance |
| `inventory` | Items bought or granted. Free items are not stored |
| `idempotency_keys` | Key, request hash and first answer; deleted after 48 h |
| `iap_transactions` | Primary key (platform, transaction id): one receipt grants once |
| `rooms`, `queue_tickets`, `matches` | Matchmaking and match lifecycle |
| `remote_config` | One row per version, so history is kept |

A wallet always equals the sum of its ledger rows; a nightly job comparing the two is a good alarm.

## Security model

| Caller | Trusted for | Proof |
|---|---|---|
| Client | Its own requests, never values | JWT (HS256, 15 min, issuer and audience checked) |
| Game server | Match results | HMAC signature with the server secret |
| Operator | Remote config | `X-Admin-Token` |

A client can never set a balance, a price, a rating or a match result, use a pen or skin on its profile it does not own, choose its opponent's seat, or see another player's room or ticket.

- **Secrets**: `PENFIGHT_JWT_SECRET`, `PENFIGHT_SERVER_SECRET`, `PENFIGHT_ADMIN_TOKEN`. Production refuses to start with development, short or shared secrets, with fake receipts, or on SQLite.
- **The device id is the guest account's password.** The client generates 32 random bytes and keeps them in secure storage. Never use a hardware id.
- **Network**: publish only `/v1`. Keep `/internal`, `/admin` and `/metrics` on the private network. TLS ends at the load balancer. CORS is off.
- **Limits**: per address, per player and stricter for `/v1/auth`; 64 KB bodies; two live matches per player.
- **Known weakness**: the result signature covers the body but not the match id in the URL, and all game servers share one secret. Someone who takes over one server, or captures its internal traffic, could sign results for other matches. Before launch, give each match its own secret, for example `hmac(master, match_id)` passed in the same environment variable. The wire format stays the same.

## Remote config and A/B tests

`GET /v1/config` returns exactly what `Config.apply_overrides()` takes. The version is in the `X-Config-Version` header.

```bash
curl -X PUT http://127.0.0.1:8000/admin/config -H "X-Admin-Token: $ADMIN" -H 'Content-Type: application/json' -d '{
  "expected_version": 0,
  "note": "faster turns, test stronger shake",
  "overrides": {"rules": {"turn_time": 15}},
  "experiments": [{"name": "shake", "variants": [
    {"name": "control", "weight": 50},
    {"name": "strong", "weight": 50, "overrides": {"feel": {"shake_intensity": 1.5}}}]}]}'
```
(Field names come from `game/core/defs/`. The game ignores names it does not know.)

- A player's bucket is `sha256("<experiment>:<player id>") % 100`: stable, and independent between experiments. Without login no experiment applies.
- Test only `feel` values with experiments. `rules` and `physics` come from the game server in online play.
- `rules.coins_win`, `coins_loss` and `coins_per_ring_out` also change what the backend pays.
- Rollback: send the old values as a new version.

## Observability

- JSON log line per request: request id, route, status, time, player. Send `X-Request-Id` to follow a call; it is returned on every response.
- `/healthz` (restart me), `/readyz` (send me traffic), `/metrics` (Prometheus).
- Worth alerting on: 5xx rate, `penfight_matches_abandoned_total`, `penfight_bad_signatures_total`, `penfight_rate_limited_total`, `penfight_game_servers_active` close to capacity.
- Game-server output: `.run/logs/<match_id>.log`.

## Scaling

- The app keeps no player state, so add copies behind a load balancer. Two exceptions live in memory: rate limits (move to Redis, or limit at the load balancer) and `LocalProcessAllocator` (one backend copy only; use a fleet allocator in production).
- Correctness under concurrency comes from the database: conditional updates, row locks and unique constraints. SQLite serializes everything and is for development only.
- Queue pairing takes one cluster-wide lock per poll. That is simple and correct, and the first thing to replace as the queue grows: a matcher worker with a Redis sorted set per region.
- Fleet allocators must keep warm servers ready and scale on free capacity. Real cloud calls are slow, so make allocation asynchronous (match status `allocating`, then poll) instead of holding the transaction open.

## Before going live

- [ ] Real Google Play and App Store validation, plus refund notifications
- [ ] Google / Apple account linking (contracts are in `app/api/auth.py`); without it a lost phone is a lost account
- [ ] A fleet allocator (Agones or GameLift) and regions
- [ ] A secret per match (see Known weakness)
- [ ] Pen and skin ownership checked in matches: the game server accepts any pen today, because the allocation does not tell it what each player owns
- [ ] Alembic migrations; tables are currently created at startup
- [ ] Account deletion and data export (GDPR; required by both stores), age handling (COPPA)
- [ ] Admin tooling: player lookup, compensation, bans, config editor, individual admin accounts
- [ ] A real name-moderation service; the built-in list is a placeholder
- [ ] Anti-cheat telemetry: win trading, coin farming in private rooms, a daily reward cap
- [ ] Load test; shared rate limits; database backups with a tested restore
- [ ] Build and run the Docker image; it has never been built
- [ ] Penetration test of the public endpoints
