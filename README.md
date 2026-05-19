# RailMitra Flutter — Demo Setup Guide

Get the Flutter demo APK running on your phone in ~10 minutes.
**No backend, no Firebase, no API token required.**

---

## What You Need

| Tool | Link |
|---|---|
| Flutter SDK (stable) | https://docs.flutter.dev/get-started/install |
| Android Studio or VS Code | https://developer.android.com/studio |
| Android phone (7.0+) with USB debugging on | — |

---

## Step 1 — Install Flutter

Follow the official guide for your OS:
👉 https://docs.flutter.dev/get-started/install

After installing, verify it works:
```bash
flutter doctor
```
All items should show ✓ (ignore iOS if you're only targeting Android).

---

## Step 2 — Create the Flutter project scaffold

Open a terminal in **this folder** (`RailMitra-Flutter/`) and run:

```bash
flutter create . --org com.railmitra --project-name rail_mitra
```

This generates the `android/`, `ios/`, and other platform folders.
Your existing `lib/` and `pubspec.yaml` files are kept as-is.

---

## Step 3 — Add Android permissions

Open `android/app/src/main/AndroidManifest.xml` and add:

```xml
<!-- Inside <manifest>, before <application> -->
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.VIBRATE" />
```

Also add `android:usesCleartextTraffic="true"` to the `<application>` tag:

```xml
<application
    android:label="RailMitra"
    android:usesCleartextTraffic="true"
    ... >
```

(See `android_manifest_patch.xml` in this folder for the exact lines.)

---

## Step 4 — Install dependencies

```bash
flutter pub get
```

---

## Step 5 — Connect your phone

1. Enable **Developer Options** on your phone (tap Build Number 7 times).
2. Enable **USB Debugging**.
3. Connect via USB — accept the prompt on your phone.
4. Verify Flutter sees it:

```bash
flutter devices
```

Your phone should appear in the list.

---

## Step 6 — Run the app

```bash
flutter run
```

The app will build and install on your phone automatically (~1–2 minutes first time).

---

## Step 7 — Build a release APK

When you're ready to share the APK file:

```bash
flutter build apk --release
```

Output:
```
build/app/outputs/flutter-apk/app-release.apk
```

Share this file directly via WhatsApp, email, or USB.

> To install: copy the APK to the phone, tap it, allow "Install from unknown sources".

---

## What the Demo Includes

The app opens immediately with **8 realistic Indian railway announcements** — no setup needed:

| Train | Route | Type | Priority |
|---|---|---|---|
| 17646 | Repalle - Secunderabad Express | Delay (42 min) | 🔴 HIGH |
| 22691 | Rajdhani Express | Departure (5 min) | 🔴 HIGH |
| 11013 | Coimbatore - Mumbai Express | Platform Change | 🔴 HIGH |
| 12163 | Mumbai CSMT - Chennai Central | Arrival | 🟠 MEDIUM |
| 07093 | Secunderabad - Guntur Special | Delay (20 min) | 🟠 MEDIUM |
| 12724 | Telangana Express | Departure | 🟠 MEDIUM |
| 56502 | Tirupati Passenger | Arrival | 🟢 LOW |
| 17057 | Devagiri Express | General | 🟢 LOW |

---

## What You Can Test

| Feature | Action |
|---|---|
| View feed | Scroll the announcement cards |
| PLAY | Tap PLAY — audio streams, player bar slides up at bottom |
| Progress bar | Drag the slider in the audio bar to seek |
| PAUSE / RESUME | Tap the play/pause icon in the audio bar |
| REPLAY | Tap the replay icon — restarts audio from beginning |
| STOP | Tap the stop icon — closes the player bar |
| REPEAT | Tap REPEAT on any card — replays that announcement |
| DONE | Tap DONE — card disappears from queue |
| Empty state | Mark all as done — shows a "Load Demo Data" button |
| Pull to refresh | Pull down the list to reload demo announcements |
| Settings | Tap ⚙️ — Load/Clear demo data, audio mode options |

---

## Project Structure

```
RailMitra-Flutter/
├── pubspec.yaml                          ← Dependencies
└── lib/
    ├── main.dart                         ← App entry point + providers
    ├── theme/
    │   └── app_theme.dart               ← Dark theme + colour palette
    ├── models/
    │   └── announcement.dart            ← Announcement, Priority, AnnouncementType
    ├── data/
    │   └── demo_data.dart               ← 8 hardcoded demo announcements
    ├── providers/
    │   ├── announcement_provider.dart   ← State: list, mark done/played
    │   └── audio_provider.dart          ← State: audioplayers wrapper
    ├── screens/
    │   ├── splash_screen.dart           ← Animated splash
    │   ├── feed_screen.dart             ← Main announcement feed
    │   └── settings_screen.dart        ← Admin/demo settings
    └── widgets/
        ├── announcement_card.dart       ← Full card with PLAY/REPEAT/DONE
        ├── audio_player_bar.dart        ← Persistent bottom player
        └── priority_badge.dart          ← Coloured priority + type badges
```

---

## Connecting to a Real Backend Later

When your backend is ready, update `lib/data/demo_data.dart` audio URLs with real ones,
and add a network layer using the `http` or `dio` package to fetch from:

- `GET /announcements/latest`
- `POST /announcements/{id}/played`

The `AnnouncementProvider` is already structured to accept a list of `Announcement` objects,
so you only need to replace the `demoAnnouncements` source with an API call.

---

## Troubleshooting

| Problem | Solution |
|---|---|
| `flutter doctor` shows errors | Install missing items it lists |
| `flutter create .` overwrites files | It won't — existing `lib/` and `pubspec.yaml` are preserved |
| Audio doesn't play | Check INTERNET permission in manifest; check network connection |
| Phone not detected | Try a different USB cable; ensure USB Debugging is on |
| Build error about `intl` | Run `flutter pub upgrade` |
