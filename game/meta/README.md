# Meta: save data and store

- `save_game.gd` (autoload `SaveGame`): wallet, owned ids, loadout, settings, stats. JSON at `user://save.json`. Changing the format? Raise `SAVE_VERSION` and add a step to `_migrate()`. The previous good save is kept as `save.json.bak` and used if the main file is lost or damaged; damaged files are kept as `save.json.damaged`.
- `store.gd` (autoload `Store`): the only code that sells things.
- `product_def.gd`: one real-money product. Files live in `data/store/`; drop a new `.tres` there and the shop lists it.
- `store_provider.gd`: what a platform store must do. `mock_store_provider.gd` always succeeds and charges nothing; it only works in debug builds. Release builds refuse real-money products and hide the COINS tab until a real provider is set.

## Changing prices
Coins and gems: `price_coins` / `price_gems` on the pen, skin or arena `.tres`. Real money: `price_label` in `data/store/*.tres` is only a fallback; the platform price wins once a real provider returns one from `get_price()`.

## Plugging in Play Billing / StoreKit
1. Add the platform plugin (GodotGooglePlayBilling for Android, a StoreKit plugin for iOS).
2. Create the products in the store console with the same ids as `data/store/*.tres`.
3. Write `class_name PlayBillingProvider extends StoreProvider`: override `purchase()`, `restore()`, `get_price()`, and return true from `is_available()`. Emit `purchase_finished` exactly once per call.
4. Verify the receipt on your own server before emitting success. Consume the purchase for coin packs; acknowledge it for one-time items.
5. At startup, once the plugin is ready: `Store.set_provider(PlayBillingProvider.new())`. The shop's TEST labels vanish because `is_test()` returns false.
6. iOS requires a visible Restore button: `Store.restore_purchases()` (already in the shop).

## Rewarded ads later
Mirror the same shape: an `AdProvider` base with `show_rewarded(placement)` and a `rewarded_finished(placement, success)` signal, plus a mock. On success call `SaveGame.add_coins()`. Skip interstitials when `SaveGame.owns(&"remove_ads")`.

## Analytics
Every purchase emits `Events.analytics_event`: `purchase_attempt`, `purchase_result`, `iap_attempt`, `iap_result`, `iap_restore`. Connect one listener to forward them to an SDK.
