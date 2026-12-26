# Online service client

`BackendClient` talks to `server/backend`. It is **off** unless `base_url` is set (or, in debug builds only, the game starts with `--backend-url=...`). Exported games refuse addresses that are not `https://`, and nothing in the game uses it yet: offline, pass-and-play and LAN are unaffected.

Try it:

```bash
server/backend/run.sh dev
tools/test.sh backend --backend-url=http://127.0.0.1:8000
```

Every call is awaited and returns a `BackendReply`: check `ok`, then use `data`, or branch on `code`. Retries, idempotency keys and expired tokens are handled inside.

## Where to plug it in

Create one instance, as an autoload named `Backend` or a child of `App`. Skip every step below when `is_enabled()` is false.

**1. Login (App, at startup)**
```gdscript
var device_id: String = SaveGame.get_setting("device_id", "")
if device_id == "":
	device_id = BackendClient.make_device_id()
	SaveGame.set_setting("device_id", device_id)
await backend.login(device_id)
```
The device id is the guest account's password. Before launch keep it in Keychain / Keystore instead of the save file.

**2. Live tuning (App, after login)**
```gdscript
var reply := await backend.get_config()
if reply.ok:
	Config.apply_overrides(reply.data)
```
To have the values at the next offline start too, write `JSON.stringify(reply.data)` to `Config.REMOTE_OVERRIDES_PATH`.

**3. Quick match (a new online screen)**
```gdscript
var reply := await backend.join_queue(region)
if reply.ok:
	reply = await backend.wait_for_match(reply.data["ticket_id"])
if reply.ok and reply.data["status"] == "matched" and reply.data["allocation"] is Dictionary:
	var match_info: Dictionary = reply.data["allocation"]
	Net.join_auth = backend.make_join_auth(match_info)
	Net.join(match_info["host"], int(match_info["port"]))
```
Rooms work the same way: `create_room` / `join_room`, `set_room_ready`, then poll `get_room` until `data["allocation"]` is set. Clear `Net.join_auth` before LAN play.

**4. Wallet and items (SaveGame becomes a cache)**

After login, after each online match and after every purchase, copy `get_wallet()` and `get_inventory()` into SaveGame. SaveGame needs one new method for this, for example `apply_server_state(coins, gems, item_ids)`. Two things must then stop happening locally in online mode:
- the match reward in `game/match_view/match_root.gd`: the backend pays it when the game server reports the result;
- `Store._try_buy()` changing SaveGame.

**5. Buying with coins or gems (Store)**

`Store.try_buy_*` returns at once, but the server needs a moment. Add an awaitable version that calls `backend.purchase(id, currency, price)` and refreshes SaveGame when it succeeds. The backend takes coins **or** gems for an item, while `Store._try_buy()` charges both prices together. No item has both prices today; decide which one is right before one does.

**6. Real money (StoreProvider)**

In the platform provider, call `backend.validate_receipt(platform, product_id, receipt)` before emitting `purchase_finished`, and consume or acknowledge the purchase only when it succeeds. The server has already granted the product, so refresh SaveGame instead of letting `Store._on_purchase_finished` add it a second time.

**7. Matching versions**

`get_catalog().data["version"]` changes whenever prices, items or rewards change. Show the server's prices when online.
