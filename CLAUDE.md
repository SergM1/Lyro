# Lyro - Floating Lyrics for Your Desktop

## What is Lyro?
A native macOS app that floats time-synced lyrics on top of every window (including fullscreen). It syncs with Spotify and Apple Music in real time. Think Apple Music lyrics, ripped out and floating over your code editor. Works with English, Russian, and any language.

## Tech Stack
- **Language:** Swift 5.9+
- **UI:** SwiftUI + AppKit (NSPanel for the floating window)
- **Min deployment:** macOS 14.0 (Sonoma)
- **Architecture:** Imperative data push via direct rootView assignment (not MVVM observation)
- **External dependencies:** NONE. Pure Apple frameworks only.
- **Build:** Xcode 16, Swift Package Manager

## Project Structure
```
Lyro/
  App/
    LyroApp.swift              // @main entry, menu bar setup, LSUIElement
    AppDelegate.swift           // NSPanel creation, URL scheme handling, 30fps timer
  Services/
    PlayerService.swift          // Polling, choosing which player to follow, track detection
    MusicPlayer.swift            // Spotify / Apple Music: AppleScript reading, permission check
    LyricsService.swift          // LRCLIB API calls
    LyricsMatcher.swift          // Picks the right LRCLIB result: synced, song length, title
    LyricsSyncEngine.swift       // Timestamp matching, line selection
    UpdateService.swift          // GitHub release update checking
  Models/
    Track.swift                  // Track name, artist, album, duration
    PlayerSnapshot.swift         // Player, track, position, play state at one poll
    LyricLine.swift              // Timestamp + text for a single line
    LyricsResult.swift           // Array of LyricLine + metadata
    LRCLIBResult.swift           // One LRCLIB search result
    AppSettings.swift            // User preferences (persisted)
  Views/
    OverlayView.swift            // Main floating lyrics SwiftUI view
    OverlayHostingView.swift     // NSHostingView subclass: hitTest, drag, resize, hover
    SettingsView.swift           // Native settings window
    OnboardingView.swift         // First-launch flow
  Utilities/
    LRCParser.swift              // Parse LRC timestamp format
    HexColor.swift               // Color <-> hex string conversion
    AdaptiveColorSampler.swift   // Screen color sampling for adaptive text
scripts/
  release.sh                     // Build, zip, create GitHub release
```

## Core Architecture

### Data Flow
PlayerService (polls Spotify and Apple Music via AppleScript) -> detects track change -> LyricsService (fetches from LRCLIB) -> LyricsSyncEngine (binary search to match playback position to lyric line) -> OverlayView (renders visible lines with opacity)

### PlayerService
- Polls via NSAppleScript every 1s while playing, every 5s otherwise
- Player choice is automatic: stays with the followed player while it plays, else switches to one that is playing, else shows a paused one (`selectSnapshot`)
- Published properties: currentTrack (Track?), playerPosition (TimeInterval), isPlaying (Bool)
- When track changes (name + artist different), triggers LyricsService fetch

### MusicPlayer
- One case per supported app; same AppleScript for both: name, artist, album, duration, player position, player state
- Spotify reports duration in milliseconds, Apple Music in seconds
- Always check `isRunning` before compiling a script: AppleScript shows a "Where is Spotify?" dialog if the app isn't installed

### LyricsService
- Fetch logic:
  1. LRCLIB search: `GET https://lrclib.net/api/search?track_name={}&artist_name={}&album_name={}`, then with fewer fields: no album, cleaned title, title only
  2. Stop at the first synced lyrics within 3s of the track's length
  3. Otherwise use the best of everything found: synced before plain, then closest length
  4. Title-only results must have the same title and length, since they can be another artist's song
  5. If nothing -> return nil, trigger "No lyrics found" notification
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
- OverlayHostingView (NSHostingView subclass) handles all interaction in AppKit
- hitTest returns nil for text areas -> clicks pass through to apps behind
- Corner grab handles (4 corners): capture mouse for resize
- Top edge strip: captures mouse for drag/reposition
- Pattern is identical to Safari Picture-in-Picture
- NO keyboard modifiers needed (avoids Raycast/Option key conflicts)

### Visual Design
- Font: SF Pro (system font) for native feel + Cyrillic support
- Text: white with dark NSShadow for readability on any background
- Current line: opacity 1.0, slightly larger weight
- Lines 1 away: opacity 0.6
- Lines 2+ away: opacity 0.35
- Transition: .animation(.easeInOut(duration: 0.25), value: indexedLine.offset)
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
| No player running | Hide overlay, notification "Nothing playing" |
| Player paused | Freeze on last line (default) or hide (configurable) |
| No lyrics found | Hide overlay, notification "No lyrics for [track]" |
| LRCLIB timeout/error | Show "No lyrics" notification |
| Network offline | Show cached lyrics if available, else hide |
| AppleScript permission denied | Alert guiding to System Settings > Privacy |

## Permissions Required
- Accessibility: for floating overlay above all apps
- Automation (Spotify and/or Music): for AppleScript polling, asked per app
- Network (outgoing): for API calls (automatic with App Sandbox)
- NO Screen Recording, Full Disk Access, or Contacts needed

## Build & Distribution
- Current version: **1.1.0**
- Repo: `github.com/SergM1/Lyro` (public)
- Unsigned build (no Apple Developer Program). Users bypass Gatekeeper via "Open Anyway"
- Distribute via GitHub Releases as .zip with .app bundle
- Release script: `./scripts/release.sh <version>` — builds, zips, creates GitHub release
- Version bump: update all 6 `MARKETING_VERSION` entries in `Lyro.xcodeproj/project.pbxproj`

## Coding Style
- Use Swift concurrency (async/await) for all network calls
- OverlayView is a plain struct — NO @Observable, @ObservedObject, or @EnvironmentObject. Data pushed via direct rootView assignment from AppDelegate's 30fps timer.
- SwiftUI observation is unreliable in borderless NSPanel outside scene graph. Only use direct rootView assignment.
- Keep files focused: one type per file
- No third-party dependencies
- Test AppleScript integration manually (not unit-testable)
- Use os.Logger for debug logging

## Animation Pitfalls
- Opacity in OverlayView MUST be inside `foregroundStyle(textColor.opacity(...))`, not a separate `.opacity()` modifier
- Do NOT use `.transaction { t in t.animation = nil }` — it kills opacity transitions. `.font()` isn't animatable anyway, so it's unnecessary.
- OverlayView uses GeometryReader for dimensions (fixes grab handle lag during resize)
