# Lyro

**Apple Music-style lyrics, floating over everything.**

Lyro is a native macOS app that displays real-time synced lyrics from Spotify and Apple Music as a floating overlay on top of all your windows — including fullscreen apps. No browser, no Electron, no dependencies. Just pure Swift and AppKit.

<!-- Add a screenshot or GIF here: ![Lyro Demo](assets/demo.gif) -->

## Features

- **Floating overlay** — lyrics stay on top of every window, including fullscreen
- **Real-time sync** — lyrics follow your playback position precisely
- **Spotify and Apple Music** — Lyro follows whichever one is playing, with nothing to switch
- **Click-through** — the overlay doesn't interfere with your workflow; clicks pass through to apps behind it
- **Drag & resize** — reposition and resize the overlay with grab handles that appear on hover
- **Adaptive text color** — automatically adjusts text color based on what's behind the overlay (optional, requires Screen Recording permission)
- **Customizable** — adjust visible line count, text color, brightness, background style, and more
- **Multi-language** — works with English, Russian, Japanese, and any language supported by LRCLIB
- **Lightweight** — menu bar app with no Dock icon, stays out of your way
- **Privacy-first** — no accounts, no telemetry, no data collection. Lyrics are fetched from the open [LRCLIB](https://lrclib.net) API

## Installation

1. Download the latest `.zip` from [Releases](https://github.com/SergM1/Lyro/releases/latest)
2. Unzip and drag **Lyro.app** to your Applications folder
3. Right-click the app → **Open** (first launch only, to bypass Gatekeeper)
4. Grant the permissions when prompted (see below)

### Requirements

- macOS 14.0 (Sonoma) or later
- [Spotify](https://www.spotify.com/download/mac/) desktop app or Apple Music (the Music app built into macOS)

### Permissions

| Permission | Why | Required? |
|-----------|-----|-----------|
| **Accessibility** | Floating overlay above all apps | Yes |
| **Automation → Spotify / Music** | Reading current track via AppleScript | Yes, for the app you use |
| **Screen Recording** | Adaptive text color (samples background behind overlay) | Optional |

### After updating

macOS ties permissions to the exact copy of the app, so it may ask for Automation again after an update. If adaptive text color stops working, open System Settings → Privacy & Security → Screen Recording, remove Lyro with **–**, add it back with **+**, and reopen Lyro. Switching it off and on isn't enough.

## Usage

- **Toggle overlay** — click the music note icon in the menu bar → Toggle Overlay
- **Move** — hover over the overlay, grab the top pill handle
- **Resize** — hover over the overlay, grab any corner handle
- **Reset position** — menu bar → Reset Position & Size
- **Settings** — menu bar → Settings (or `Cmd+,`)
- **Raycast integration** — use `lyrics://toggle`, `lyrics://show`, `lyrics://hide` URL schemes

## Settings

| Setting | Description |
|---------|-------------|
| Visible Lines | Number of lyric lines shown (1–10) |
| Background Style | Vibrancy blur or semi-transparent tint |
| Pause Behavior | Freeze on last line or hide overlay |
| Text Color | Custom color picker with hex input |
| Adaptive Text Color | Auto-switch between light/dark based on background |
| Current/Faded Brightness | Adjust emphasis between current and surrounding lines |
| Launch at Login | Start Lyro automatically |

## Building from Source

```bash
git clone https://github.com/SergM1/Lyro.git
cd Lyro
open Lyro.xcodeproj
```

Build and run with Xcode 16+. No external dependencies — everything uses Apple frameworks.

## How It Works

1. **PlayerService** polls Spotify and Apple Music every second while playing (every 5s otherwise) via AppleScript to get the current track and playback position
2. **LyricsService** fetches synced lyrics from the [LRCLIB](https://lrclib.net) API (3M+ songs, no auth required), matching the song's length so you get the right version. Both players use LRCLIB, because Apple Music doesn't share its lyrics with other apps
3. **LyricsSyncEngine** uses binary search to match the playback position to the correct lyric line
4. **OverlayView** renders the visible lines in a floating `NSPanel` with opacity-based emphasis

## Tech Stack

- Swift 5.9+ / SwiftUI + AppKit
- NSPanel for the floating overlay
- AppleScript for Spotify and Apple Music integration
- Zero third-party dependencies

## License

[MIT](LICENSE)
