# Lyro - Floating Lyrics for Your Desktop

## What is Lyro?
A native macOS app that floats time-synced lyrics on top of every window (including fullscreen). It syncs with Spotify in real time. Think Apple Music lyrics, ripped out and floating over your code editor. Works with English, Russian, and any language.

## Tech Stack
- **Language:** Swift 5.9+
- **UI:** SwiftUI + AppKit (NSPanel for the floating window)
- **Min deployment:** macOS 14.0 (Sonoma)
- **Architecture:** MVVM with @Observable / @Published state
- **External dependencies:** NONE. Pure Apple frameworks only.
- **Build:** Xcode 16, Swift Package Manager

## Project Structure
```
Lyro/
  App/
    LyroApp.swift              // @main entry, menu bar setup, LSUIElement
    AppDelegate.swift           // NSPanel creation, URL scheme handling
  Services/
    SpotifyService.swift         // AppleScript polling, track detection
    LyricsService.swift          // LRCLIB API calls
    LyricsSyncEngine.swift       // Timestamp matching, line selection
  Models/
    Track.swift                  // Track name, artist, album, duration
    LyricLine.swift              // Timestamp + text for a single line
    LyricsResult.swift           // Array of LyricLine + metadata
    AppSettings.swift            // User preferences (persisted)
  Views/
    OverlayView.swift            // Main floating lyrics SwiftUI view
    SettingsView.swift           // Native settings window
    OnboardingView.swift         // First-launch flow
    GrabHandleView.swift         // Corner + top edge interactive handles
  Utilities/
    LRCParser.swift              // Parse LRC timestamp format
    NotificationHelper.swift     // macOS notification wrapper
```

## Core Architecture

### Data Flow
SpotifyService (polls every 0.5s via AppleScript) -> detects track change -> LyricsService (fetches from LRCLIB) -> LyricsSyncEngine (binary search to match playback position to lyric line) -> OverlayView (renders visible lines with opacity)

### SpotifyService
- Polls Spotify via NSAppleScript every 0.5 seconds
- Published properties: currentTrack (Track?), playerPosition (TimeInterval), isPlaying (Bool), isSpotifyRunning (Bool)
- When track changes (name + artist different), triggers LyricsService fetch
- Timer pauses when Spotify is not running
- AppleScript: `tell application "Spotify"` to get name, artist, album, duration, player position, player state

### LyricsService
- Fetch logic:
  1. LRCLIB search: `GET https://lrclib.net/api/search?track_name={}&artist_name={}&album_name={}`
  2. If syncedLyrics field exists -> parse LRC, return synced
  3. If only plainLyrics -> return plain with no-sync flag
  4. If nothing -> return nil, trigger "No lyrics found" notification
- Caches most recent result to avoid refetching same track
- LRCLIB: no auth needed, no rate limit documented, ~3M lyrics, strong Russian coverage

### LyricsSyncEngine
- Takes parsed [LyricLine] array + current playback position
- Binary search for last line where timestamp <= current position
- Published: currentLineIndex, visibleLines (based on configured line count)

### LRC Parser
- Regex: `\[(\d{2}):(\d{2})\.(\d{2,3})\]\s*(.*)`
- Convert to TimeInterval: minutes * 60 + seconds + fractional
- Preserve empty lines (instrumental breaks)
- Output: sorted [LyricLine] array

## Overlay Window (NSPanel)

### Configuration
```swift
let panel = NSPanel(
  contentRect: initialFrame,
  styleMask: [.nonactivatingPanel, .borderless],
  backing: .buffered,
  defer: false
)
panel.level = .floating
panel.isOpaque = false
panel.backgroundColor = .clear
panel.hasShadow = false
panel.ignoresMouseEvents = false  // panel itself accepts events
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
```

### Click-Through ("Hologram" Effect)
- Lyric text views override `hitTest(_ point: NSPoint)` to return nil -> all clicks pass through
- Corner grab handles (4 corners, ~12x12pt): do NOT override hitTest, capture mouse for resize
- Top edge strip (full width, ~8pt): captures mouse for drag/reposition
- Pattern is identical to Safari Picture-in-Picture
- NO keyboard modifiers needed (avoids Raycast/Option key conflicts)

### Visual Design
- Font: SF Pro (system font) for native feel + Cyrillic support
- Text: white with dark NSShadow for readability on any background
- Current line: opacity 1.0, slightly larger weight
- Lines 1 away: opacity 0.6
- Lines 2+ away: opacity 0.35
- Transition: withAnimation(.easeInOut(duration: 0.3))
- Background: toggleable vibrancy blur (NSVisualEffectView) or semi-transparent dark tint
- Grab handles: nearly invisible, opacity 0 -> 0.3 on hover

## Settings (via @AppStorage / UserDefaults)

| Setting | Type | Default |
|---------|------|---------|
| visibleLineCount | Int | 3 |
| backgroundStyle | Enum | .vibrancyBlur |
| pauseBehavior | Enum | .freeze |
| launchAtLogin | Bool | false |
| overlayPosition | CGPoint | Bottom-center |
| overlaySize | CGSize | 400x200pt |
| currentLineBrightness | Double | 1.0 |
| fadedLineBrightness | Double | 0.4 |

Settings window: native macOS-style, accessible from menu bar icon.

## Menu Bar
- LSUIElement = true (no Dock icon)
- Menu bar icon with dropdown: Toggle On/Off, Settings, Quit
- Lightweight, stays out of the way

## URL Scheme (Raycast Integration)
- `lyrics://toggle` - toggle overlay visibility
- `lyrics://show` - show overlay
- `lyrics://hide` - hide overlay
- Handled in AppDelegate via application(_:open:) or onOpenURL

## Error Handling
| Scenario | Behavior |
|----------|----------|
| Spotify not running | Hide overlay, notification "Nothing playing" |
| Spotify paused | Freeze on last line (default) or hide (configurable) |
| No lyrics found | Hide overlay, notification "No lyrics for [track]" |
| LRCLIB timeout/error | Show "No lyrics" notification |
| Network offline | Show cached lyrics if available, else hide |
| AppleScript permission denied | Alert guiding to System Settings > Privacy |

## Permissions Required
- Accessibility: for floating overlay above all apps
- Automation (Spotify): for AppleScript polling
- Network (outgoing): for API calls (automatic with App Sandbox)
- NO Screen Recording, Full Disk Access, or Contacts needed

## Implementation Phases
1. **Core Loop:** SpotifyService + LyricsService (LRCLIB only) + LyricsSyncEngine + basic OverlayView. Just get lyrics floating on screen.
2. **Overlay Polish:** NSPanel click-through, grab handles, vibrancy/tint background, line opacity animations.
3. **Settings + Menu Bar:** Settings window, @AppStorage, menu bar icon.
4. **Onboarding + Distribution:** First-launch flow, URL scheme, Launch at Login (SMAppService), GitHub release.

## Build & Distribution
- Git from day one, private repo during dev
- Unsigned build (no Apple Developer Program). Users bypass Gatekeeper via "Open Anyway"
- Distribute via GitHub Releases as .zip with .app bundle
- Open source after v1 is stable

## Coding Style
- Use Swift concurrency (async/await) for all network calls
- Use @Observable (macOS 14+) for view models where possible
- Keep files focused: one type per file
- No third-party dependencies
- Test AppleScript integration manually (not unit-testable)
- Use os.Logger for debug logging
