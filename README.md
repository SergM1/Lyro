# Lyro

**Apple Music-style lyrics, floating over everything.**

Lyro is a native macOS app that displays real-time synced lyrics from Spotify and Apple Music as a floating overlay on top of all your windows — including fullscreen apps. No browser, no Electron, no dependencies. Just pure Swift and AppKit.

<!-- Add a screenshot or GIF here: ![Lyro Demo](assets/demo.gif) -->

## Features

- **Floating overlay** — lyrics stay on top of every window, including fullscreen
- **Real-time sync** — lyrics follow your playback position precisely
- **Spotify and Apple Music** — Lyro follows whichever one is playing, with nothing to switch
- **Click-through** — the overlay doesn't interfere with your workflow; clicks pass through to apps behind it
- **Drag & resize** — rest the pointer on the lyrics, then drag them from anywhere or pull an edge
- **Scroll through the song** — scroll the lyrics and the song moves to the line you stop on
- **Wrong lyrics? One click** — Lyro switches to the next best match and remembers it for that song
- **Auto-scroll** — for songs whose lyrics have no timings, at a pace you can correct by scrolling
- **Adaptive text color** — automatically adjusts text color based on what's behind the overlay (optional, requires Screen Recording permission)
- **Customizable** — adjust visible line count, text color, brightness, background style, and more
- **Multi-language** — works with English, Russian, Japanese, and any language supported by LRCLIB
- **Lightweight** — menu bar app with no Dock icon, stays out of your way
- **Privacy-first** — no accounts, no telemetry, no data collection. Lyrics are fetched from the open [LRCLIB](https://lrclib.net) API. A wrong entry is reported there only when you click Report

## Installation

1. Download the latest `.zip` from [Releases](https://github.com/SergM1/Lyro/releases/latest)
2. Unzip and drag **Lyro.app** to your Applications folder
3. Open it. The first time, macOS blocks it because it isn't signed with an Apple developer account: go to System Settings → Privacy & Security and click **Open Anyway**
4. The welcome window explains each permission and lets you try the controls on real lyrics. It takes about a minute

### Requirements

- macOS 14.0 (Sonoma) or later
- [Spotify](https://www.spotify.com/download/mac/) desktop app or Apple Music (the Music app built into macOS)

### Permissions

| Permission | Why | Required? |
|-----------|-----|-----------|
| **Accessibility** | Only for passing a click on the lyrics to the app behind while the frame shows. Without it, Lyro catches the first click and lets the next one through | Optional |
| **Automation → Spotify / Music** | Reading current track via AppleScript | Yes, for the app you use |
| **Screen Recording** | Adaptive text color (samples background behind overlay) | Optional |

### After updating

macOS ties permissions to the exact copy of the app, so it may ask for Automation again after an update. If adaptive text color or passing clicks through stops working, open System Settings → Privacy & Security → Screen Recording (or Accessibility), remove Lyro with **–**, add it back with **+**, and reopen Lyro. Switching it off and on isn't enough.

## Usage

- **Show the controls** — rest the pointer on the lyrics for half a second. A thin frame and a small bar appear
- **See what a button does** — point at it. Hints can be turned off in Settings
- **Move** — drag the lyrics from anywhere inside the frame. Near a screen edge they glide into place
- **Resize** — drag any edge or corner of the frame
- **Move through the song** — scroll while the frame shows. The song jumps to the line you stop on, and the bar offers the way back for a few seconds. Needs lyrics with timings
- **Wrong lyrics** — the lines with an x on the bar. Lyro shows the next best match, with Undo. When nothing is left, it hides the lyrics for that song only and can report the entry to LRCLIB
- **Auto-scroll** — the lines with an arrow on the bar, only for lyrics without timings. The pace is a guess: scroll to the line you hear, and Lyro adjusts the rest and remembers it for the song
- **Hide or show** — press `⌃⌘L` (change it in Settings), use the crossed eye on the bar, or the menu bar icon
- **Quick settings** — the sliders button on the bar: lines, color and brightness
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
| Show or Hide Lyrics | The keyboard shortcut, `⌃⌘L` by default |
| Button Hints | Says what a button on the bar does when you point at it. On by default |
| Pass Clicks Through | Shows whether Accessibility is allowed |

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
4. **LyricsLayer** draws each line once and lets the graphics chip move and fade it, in a floating `NSPanel`. That keeps the motion at the screen's full rate for about 1% of one processor core

## Tech Stack

- Swift 5.9+ / SwiftUI + AppKit
- NSPanel for the floating overlay
- AppleScript for Spotify and Apple Music integration
- Zero third-party dependencies

## License

[MIT](LICENSE)
