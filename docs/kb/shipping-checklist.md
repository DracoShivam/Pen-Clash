# Shipping checklist

For producers and release engineers. How to make each build: [build-and-release](build-and-release.md). Unticked means not done or not verified.

## Build setup
- [ ] Replace the placeholder id `com.example.penfight` in `export_presets.cfg` (Android, iOS, macOS)
- [ ] Turn on ETC2/ASTC texture import in Project Settings (needed for phones)
- [ ] Set version name and code for each release
- [ ] Supply final icons and splash screen
- [ ] Remove Internet and Wi-Fi permissions if LAN play is cut

Export templates for 4.8 are present on the build machine. Presets exist for Android, iOS, macOS and Linux Server. Build with `tools/export.sh "Android" release`.

## Android
- [ ] Install the Android SDK and JDK, and set them in Godot's Editor Settings
- [ ] Create a release keystore. Store it and its password outside the repository, with a backup
- [ ] Export an app bundle (AAB). The preset currently writes an APK
- [ ] Meet Google Play's current target API level
- [ ] Complete the Data safety form and content rating

## iOS
- [ ] Apple Developer account, bundle id, signing team
- [ ] Export the Xcode project, archive on a Mac
- [ ] Local network permission text (`NSLocalNetworkUsageDescription`) for LAN play
- [ ] Privacy manifest and App Privacy answers
- [ ] Visible Restore Purchases button (in the shop already)

## Store page
- [ ] Icon, feature graphic, phone screenshots, short trailer
- [ ] Name and trademark check on "Pen Fight"
- [ ] Description, keywords, support address, privacy policy link

## Privacy and compliance
- [ ] Privacy policy
- [ ] Decide the target age. A school theme attracts children: check COPPA, GDPR-K and Google's Families policy before adding ads or analytics
- [ ] Consent flow before any analytics or ads
- [ ] Account and data deletion, required once accounts exist
- [ ] Font licences shown in credits
- [ ] Filter for player names shown to others

## Safety before release
- [x] The test store is switched off in release builds
- [ ] Confirm F1 and the four-finger panel do nothing in a release build
- [ ] Production secrets set for the backend, if online

## Performance budget (targets, not measured)

| Item | Target |
|---|---|
| Frame rate | 60 on mid-range, 30 minimum on low-end |
| Physics | under 3 ms per frame at 120 ticks |
| Draw calls | under 150 in a match |
| Download | under 100 MB |
| Memory | under 400 MB |
| Heat | 20 minutes of play without throttling |

Outlines draw every mesh a second time and the impact frame reads back the screen. Measure both on a low-end phone first.

## Device matrix (nothing tested on hardware yet)

| Type | Check |
|---|---|
| Low-end Android, 3 GB memory | Frame rate, heat, load time |
| Mid-range Android, tall screen | Layout, gestures against system navigation |
| Small iPhone | Text size, thumb reach |
| iPhone with notch or island | Safe areas |
| Tablet | Wide layout |
| Two phones on one Wi-Fi | LAN, screen lock, incoming call mid-match |

## Accessibility
- [x] Screen shake slider, vibration switch
- [ ] Reduced-motion preset in Settings (`feel_calm.tres` exists, unused)
- [ ] Flash warning or switch for impact frames (photosensitivity)
- [ ] Pink and cyan told apart by shape as well as colour
