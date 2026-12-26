# Build and release

How to build every target, what was proven to work, and what is missing for the stores. Store pages, privacy and device testing are in the [shipping checklist](shipping-checklist.md).

Nothing here uploads or publishes anything.

## Commands

| I want | Command | Output |
|---|---|---|
| Everything this Mac can build | `tools/build_all.sh` | `build/`, two local images |
| Only some steps | `tools/build_all.sh --mac --server` | logs in `build/logs/` |
| x86_64 server for a cloud host | `tools/build_all.sh --amd64 --server --server-image` | `build/server/` |
| One preset | `tools/export.sh "macOS (dev build)" release` | path from the preset |

`tools/export.sh` builds **debug** unless you add `release`. `tools/build_all.sh` builds **release** unless you add `--debug`. Debug builds contain the tuning panel and the free test store. Browser builds: [web build](web-build.md).

### Run the results locally

```bash
# game server, reachable from this machine only
docker run --rm --name pf-server -p 127.0.0.1:7777:7777/udp penfight-server:local --once
tools/gd.sh -- --join=127.0.0.1 --auto-ready --autoplay      # run this twice, in two terminals

# backend, development mode with SQLite
docker run --rm -p 127.0.0.1:8000:8000 \
  -e PENFIGHT_ENV=development -e PENFIGHT_ALLOCATOR=fake penfight-backend:local

# backend plus Postgres; "down -v" also deletes the test database
cd server/backend && docker compose up --build --wait
docker compose down -v
```

"Pen or arena data differs" means the server was exported from other data than the client. Export both from the same files.

## Verified on 26 Dec 2026

Machine: Apple M4 Pro, Godot 4.8.stable, Docker 29.7. Times depend on caches.

| Step | Result | Size | Time |
|---|---|---|---|
| macOS export, universal | Launched, reached a bot match (screenshot), quit with code 0, in debug and release | 61 MB zip, 2.3 MB of it game data | 9 to 54 s |
| Linux server export, x86_64 | Hosts in a container under emulation. No match played on it | 76 MB + 2.2 MB pck | 14 s |
| Linux server export, arm64 | See next row | 68 MB + 2.3 MB pck | 8 s |
| Server image, arm64 | Two bot clients on the Mac played a full match, 2-0, server exited 0 | 96 MB compressed, 359 MB on disk | 15 s |
| Server image, x86_64 | Logs `event=hosting`, stops cleanly on `docker stop` | 99 MB, 355 MB on disk | 42 s |
| Backend image | `/healthz` and guest login return 200. Without secrets it refuses to start | 70 MB, 325 MB on disk | 11 to 25 s |
| Backend + Postgres (compose) | `/healthz`, `/readyz` and login return 200, player row is in Postgres | - | 15 s |
| iOS, scratch copy only | Xcode project exported and compiled unsigned. Never signed or run | 90 MB debug app | 11 s + 19 s |
| iOS, this project | **Fails**, see [iOS](#ios) | - | - |
| Android | **Fails**, see [Android](#android) | - | - |

### Problems found and fixed today

| Problem | Fix |
|---|---|
| Backend image crashed at start (`IndexError` in `app/config.py`): the image folder was less deep than the repository | `WORKDIR /srv/server/backend` |
| `server/Dockerfile` expected other paths than the preset writes | Rewritten; build context is now the repository root |
| `docker logs` stayed empty: release builds buffer their output | `stdbuf -oL` in the entry point |
| The iOS local network text used an option that Godot 4.8 does not have and silently ignores | Moved to `application/additional_plist_content` |
| Server test clients and the editor plugin's scripts were packed into builds | Export filters |

## What is inside a client build

Checked in the macOS release export:

- [x] No files from `tests/`, `tools/`, `docs/`, `server/` (backend included). Only the name of the editor plugin remains, inside the project settings.
- [x] Tuning panel does not open in a release build with `--tuning=feel`.
- [x] It **does** open with `--dev --tuning=feel`. The panel's code is in every client build. To remove it from store builds, `--dev` has to be ignored there; that is a code change in `game/devtools/dev_tools.gd`.
- [x] The test store is off in release builds (read in `game/meta/store.gd`, not clicked through).

F1 and the four-finger tap use the same check as `--tuning`, but were not pressed by hand.

## Android

The engine's exact complaints:

```
Debug keystore not configured in the Editor Settings nor in the preset.
Invalid Java SDK setup.
Unable to find Android SDK package 'platform-tools'.
```

More may appear once these are fixed. Versions below come from the 4.8 export template.

**Build machine**
- [ ] JDK 17. Set `export/android/java_sdk_path` in Editor Settings
- [ ] Android SDK. Set `export/android/android_sdk_path`. Packages: `platform-tools`, `platforms;android-36`, `build-tools;36.1.0`, command-line tools
- [ ] NDK `29.0.14206865` (named by the Gradle template)
- [ ] Debug keystore: `export/android/debug_keystore`, `debug_keystore_user`, `debug_keystore_pass`

```bash
keytool -genkeypair -keystore debug.keystore -storepass android -keypass android \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug"
```

**Signing**
- [ ] Create a release (upload) keystore. Keep it and its password outside the repository, with a backup
- [ ] Pass it by environment, never in `export_presets.cfg`: `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, `_PASSWORD`
- [ ] Turn on Play App Signing: Google holds the app key, you sign uploads with the upload key

**Preset**
- [ ] Replace the placeholder `com.example.penfight`. It can never change after the first upload
- [ ] For Google Play: `gradle_build/use_gradle_build=true`, `gradle_build/export_format=1` (AAB) and an `.aab` export path. Install the Android build template first (Project menu). Today the preset writes an APK, which is only good for direct installs
- [ ] Target API: the template uses 36, minimum 24. Check Google Play's current requirement before release
- [x] 64-bit: `arm64-v8a` only. Very old 32-bit phones are not supported
- [x] Permissions: INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, VIBRATE
- [ ] Check that LAN discovery works on a real phone; some block Wi-Fi broadcasts
- [ ] Icons: `launcher_icons/main_192x192`, `adaptive_foreground_432x432`, `adaptive_background_432x432`, `adaptive_monochrome_432x432`. All unset
- [ ] Turn on ETC2/ASTC import (see iOS)

## iOS

The engine's exact complaints:

```
App Store Team ID not specified.
ETC2/ASTC texture compression is required for iOS export.
```

With both filled in on a scratch copy (dummy team id), the project exported and compiled with Xcode 27.

- [ ] Set `rendering/textures/vram_compression/import_etc2_astc=true` in Project Settings. It re-imports textures, so do it when nobody else is working. Not changed today
- [ ] Apple Developer account; set `application/app_store_team_id`
- [ ] Replace the placeholder `com.example.penfight` and register the real id
- [ ] Set `application/export_project_only=true` to get an Xcode project; otherwise Godot also tries to archive and sign
- [ ] Certificates and provisioning: automatic signing in Xcode, or fill `application/provisioning_profile_uuid_release` and `code_sign_identity_release`
- [ ] `application/export_method_release`: App Store for TestFlight and release
- [ ] App icon. An opaque 1024x1024 image is needed
- [x] Local network text (`NSLocalNetworkUsageDescription`)
- [ ] `game/net/lan_discovery.gd` broadcasts to 255.255.255.255. iOS needs Apple's multicast entitlement (`com.apple.developer.networking.multicast`) for that, requested from Apple. Without it, finding hosts will likely fail; joining by address does not need it. Test on a device
- [ ] Camera, microphone and photo texts are generated empty. The game uses none of them. If App Store Connect objects, fill them in under `privacy/`
- [x] Privacy manifest is generated: no tracking; file time, boot time and disk space reasons declared. Review it before submitting
- [ ] App Tracking Transparency is not needed while there are no ads or tracking. Adding an ad or attribution SDK changes this, the manifest and the App Privacy answers

## Release checklist

**Version**
- [ ] Same version name in `version/name` (Android) and `application/short_version` (iOS, macOS). It is `0.1.0`; macOS has none
- [ ] Raise `version/code` (Android) and `application/version` (iOS) on every upload
- [ ] Release server and clients from the same files: different pen, arena or rule data refuses to connect

**Build**
- [ ] `tools/test.sh` passes
- [ ] Build with `release`, never the debug default
- [ ] Repeat the "inside a client build" checks. Unpack the export and list packed game folders:

```bash
strings -a "Pen Fight.app/Contents/Resources/Pen Fight.pck" | grep -E '^(res://)?(server|tests|tools|docs)/'
```

- [ ] The output is empty

**Server**
- [ ] Regenerate the catalog: `server/backend/run.sh catalog`
- [ ] Build x86_64 images (`--amd64`) and play a full match against one on real x86_64 hardware
- [ ] Three different secrets of 32+ characters, Postgres, `PENFIGHT_FAKE_IAP_ENABLED=false`, a real allocator
- [ ] Never deploy `docker-compose.yml`: its passwords are public

**macOS, if it is ever given to players**
- [ ] Developer ID signature and notarization. Today's build is signed ad hoc, so other Macs will block it
