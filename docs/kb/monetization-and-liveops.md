# Monetization and live ops

For producers. There are no real purchases yet. The structure is in place and the shop runs on a test store that charges nothing.

## Prices today

| Pen | Price | | Skins | Price |
|---|---|---|---|---|
| Classic, Big Chonk, Needle | Free | | First skin of each pen | Free |
| Lancer | 400 coins | | 12 other skins | 150 to 900 coins |
| Bouncer | 600 coins | | Needle Ultraviolet | 40 gems |
| Spinner | 800 coins | | Spinner Midnight | 60 gems |

All arenas are free. To change a price, edit `price_coins` or `price_gems` on the item. If both are set, the game's shop charges **both**.

## Coins in

| Source | Coins |
|---|---|
| New player | 300 |
| Win | 50 |
| Loss | 15 |
| Each round won by ring-out | 10 |
| Pass-and-play match | 15, whatever the result |

A 2-0 win against a bot pays 70. All three locked pens cost 1800 coins, so after the starting 300 a player needs about 22 such wins. All coin-priced skins together cost several thousand more. Gems cannot be earned by playing.

Reward amounts are in `data/rules/default_rules.tres`.

## Sample real-money products (`data/store/`)

| Product | Shown price | Gives |
|---|---|---|
| Pocket Change | $0.99 | 500 coins |
| Lunch Money | $2.99 | 1800 coins |
| Tuck Shop Heist | $6.99 | 5000 coins, 10 gems |
| Starter Bundle | $1.99 | Lancer, 600 coins, 20 gems (once) |
| No Ads, Ever | $3.99 | Placeholder; the game has no ads |

**Pricing problem:** the only way to get gems is 20 from the one-time bundle or 10 per $6.99 pack. The 60-gem skin would cost over $27 in packs. Fix this before launch.

## Guardrails
1. Pens are gameplay. Keep every pen earnable with coins at a fair pace.
2. Never sell a pen for gems only.
3. A pen that costs more must not win more. Run the simulator before pricing one.
4. Sell looks: skins and [cosmetics](cosmetics.md) (trails, hit effects, idle animations, ring-out effects, victory poses). They cannot change a result.
5. No hidden odds. If random rewards are ever added, publish the odds and check local law.

**Status:** after the balance pass, paid pens do not win more than free ones: Lancer 53%, Bouncer 55%, Spinner 41%, against 50 to 53% for the free pens. The problem is now the reverse: Spinner costs most and wins least.

Coins are sold for money and buy pens, so a paying player gets options sooner. That is acceptable only while pens stay sidegrades.

## Seams for later

| Need | Where it plugs in |
|---|---|
| Google or Apple billing | A `StoreProvider` given to `Store.set_provider()`. Steps: [game/meta/README.md](../../game/meta/README.md) |
| Receipt checks | `server/backend/`, `POST /v1/iap/validate`. Google and Apple checks are **stubs** |
| Server-side wallet | Exists in the backend with a ledger. A client class exists; the game does not use it yet |
| Live tuning | `Config.apply_overrides()`; the backend serves matching data at `/v1/config` with experiment variants. The game does not fetch it yet |
| Analytics | Listen to `Events.analytics_event`. Purchases are reported; match events are not |
| Rewarded ads | Planned; the suggested shape is in `game/meta/README.md` |

## Before real money
1. Write the real store provider. Release builds already refuse the test store, so nothing is granted for free, and nothing can be bought.
2. Finish the Google and Apple receipt checks, including refunds.
3. Connect the game to the server wallet. The local save can be edited by a player.
4. Add account linking so purchases survive a new phone.
5. Add the legal items in the [shipping checklist](shipping-checklist.md).
