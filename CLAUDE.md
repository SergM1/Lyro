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
    AppDelegate.swift           // NSPanel creation, URL scheme handling, line timer, moving the song
    OverlayControls.swift       // Hover state, bar, quick settings, notices, passing clicks on
  Services/
    PlayerService.swift          // Polling, choosing which player to follow, track detection
    MusicPlayer.swift            // Spotify / Apple Music: AppleScript reading, permission check
    LRCLIBClient.swift           // LRCLIB API calls: search, reporting wrong lyrics
    LyricsService.swift          // Runs the search, rejecting lyrics and undoing it
    LyricsSearch.swift           // One song's search: queries left, results, rejected ones (pure)
    LyricsPacing.swift           // Guesses line times for lyrics without timings (pure, tested)
    SongMemory.swift             // Per song, in UserDefaults: rejected lyrics, pace corrections
    LyricsMatcher.swift          // Picks the right LRCLIB result: synced, song length, title
    LyricsSyncEngine.swift       // Timestamp matching: which line is being sung
    LyricsMotion.swift           // Where the column sits, spring motion, scrolling (pure, tested)
    LyricsScroller.swift         // Runs LyricsMotion on a display link, only while moving
    HotKey.swift                 // Global shortcut (Carbon, no permission needed)
    UpdateService.swift          // GitHub release update checking
  Models/
    Track.swift                  // Track name, artist, album, duration
    PlayerSnapshot.swift         // Player, track, position, play state at one poll
    LyricLine.swift              // Timestamp + text for a single line
    LyricsResult.swift           // Array of LyricLine + metadata
    LRCLIBResult.swift           // One LRCLIB search result
    AppSettings.swift            // User preferences (persisted)
    LyricsStyle.swift            // Line count and brightness per line
    BarHint.swift                // What each button on the bar does
    OnboardingGuide.swift        // Welcome window: music app, permissions, lessons (tested)
    DemoSong.swift               // The song that plays in the welcome window
    KeyShortcut.swift            // The show/hide shortcut, default ⌃⌘L
  Views/
    LyricsLayer.swift            // Draws the lines, then moves and fades them. Redraws one only while its boldness changes
    LyricsColumn.swift           // Line positions, including lines that wrap
    OverlayHostingView.swift     // The panel's view: frame, drag, resize, clicks, scrolling
    FloatingPanel.swift          // Small panel for the bar, quick settings and notices
    ControlBarView.swift, QuickSettingsView.swift, NoticeView.swift, TimeLabelView.swift
    LandingOutlineView.swift, KeyCapsView.swift, ShortcutRecorderView.swift
    BarHintView.swift, HoverReader.swift // Hints for the bar's buttons, hover that works while another app is active
    SettingsView.swift           // Native settings window
    OnboardingView.swift         // The welcome window
  Utilities/
    LRCParser.swift              // Parse LRC timestamp format
    HexColor.swift               // Color <-> hex string conversion
    AdaptiveColorSampler.swift   // Screen color sampling for adaptive text
    ClickForwarder.swift         // Sends a click to the app behind (needs Accessibility)
    ScreenRecordingPermission.swift, ClockText.swift
scripts/
  release.sh                     // Build, zip, create GitHub release
```

## Core Architecture

### Data Flow
PlayerService (polls Spotify and Apple Music via AppleScript) -> detects track change -> LyricsService (fetches from LRCLIB) -> LyricsSyncEngine (binary search to match playback position to lyric line) -> LyricsScroller (glides there) -> LyricsLayer (moves and fades the lines)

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
  4. Title-only results must have the same title and length, since they can be another artist's song. Once lyrics by the right artist are found, they must have the same artist too
  5. If nothing -> return nil, trigger "No lyrics found" notification
- Caches most recent result to avoid refetching same track
- LRCLIB: no auth needed, no rate limit documented, ~3M lyrics, strong Russian coverage

### Wrong Lyrics
- The bar button rejects the current LRCLIB entry (by id) for this song, plus copies with the same words, then continues the search
- Nothing left: the lyrics hide for this song only (`isHiddenForSong`). Toggling then offers the rejected ones back
- Report shows only when the entry's own title and artist match the song. `POST /api/flag` needs a proof of work (a few seconds, off the main thread). NEVER send one in tests: it is public

### Lyrics Without Timings
- Default: stand still, all lines equally bright, a notice offers auto-scroll once per song
- Auto-scroll (`autoScroll`, one choice for all songs): `LyricsPacing` guesses timestamps, and the normal line timer follows them, so it costs no extra energy
- Scrolling moves only the lyrics. With auto-scroll on, the line it settles on becomes a fixed point for the pace

### Onboarding
- Teaches with the real overlay, not a copy: it floats over the welcome window as a child window and plays `DemoSong`. While `AppDelegate.guide` is set, no player is polled
- Order: music app, permissions with reasons (only Automation is required), five lessons that tick themselves off, Start
- macOS restarts Lyro after Screen Recording is allowed, so the chosen player is saved and onboarding continues there
- Quitting closes the welcome window too: `applicationShouldTerminate` stops that from counting as the user closing it
- To see it again: `defaults delete smlsv.Lyro onboardingCompleted`, then restart Lyro

### LyricsSyncEngine
- Takes parsed [LyricLine] array + current playback position
- Binary search for last line where timestamp <= current position
- Holds: currentLineIndex, timing (none, estimated, synced)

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
panel.ignoresMouseEvents = true  // until the frame shows
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
```

### Controls and Click-Through
- Idle: the panel ignores the mouse, so every click goes to the app behind
- Pointer rests on the lyrics for 0.5s: a frame and bar appear, and the panel takes the mouse
- Drag inside the frame moves, drag an edge or corner resizes, let go near a screen edge glides into place
- Click without dragging: sent on to the app behind if Accessibility is allowed. Otherwise Lyro catches one click and steps aside until the pointer moves away
- Scroll: moves the lyrics; 0.28s after the last scroll the nearest line settles and the song is moved there. The bar offers the way back for 6s. Without timings only the lyrics move
- After a seek, players report the old position for a moment: `PlayerService` ignores polls while `pendingSeeks > 0`
- NO keyboard modifiers needed (avoids Raycast/Option key conflicts)

### Visual Design
- Font: SF Pro (system font) for native feel + Cyrillic support
- Text: white with dark NSShadow for readability on any background
- Current line: opacity 1.0, slightly larger weight
- Lines 1 away: opacity 0.6
- Lines 2+ away: opacity 0.35
- Motion: critically damped spring at the screen's refresh rate (120Hz), running only while something moves
- Background: toggleable vibrancy blur (NSVisualEffectView) or semi-transparent dark tint
- Frame: 1.5pt line with a faint opposite outline, only while the pointer rests on the lyrics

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
| autoScroll | Bool | false |
| showsButtonHints | Bool | true |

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
- Accessibility (optional): for passing clicks on the lyrics to the app behind
- Automation (Spotify and/or Music): for AppleScript polling, asked per app
- Network (outgoing): for API calls (automatic with App Sandbox)
- NO Screen Recording, Full Disk Access, or Contacts needed

## Build & Distribution
- Current version: **1.2.1**
- Repo: `github.com/SergM1/Lyro` (public)
- Unsigned build (no Apple Developer Program). Users bypass Gatekeeper via "Open Anyway"
- Distribute via GitHub Releases as .zip with .app bundle
- Release script: `./scripts/release.sh <version>` — builds, zips, creates GitHub release
- Version bump: update all 6 `MARKETING_VERSION` entries in `Lyro.xcodeproj/project.pbxproj`

## Coding Style
- Use Swift concurrency (async/await) for all network calls
- The lyrics are plain Core Animation layers, not SwiftUI. AppDelegate pushes new values with `hostingView.lyrics.show(...)`.
- SwiftUI observation is unreliable in borderless NSPanel outside scene graph. Panels that use SwiftUI (bar, quick settings) get values by direct assignment.
- Keep files focused: one type per file
- No third-party dependencies
- Test AppleScript integration manually (not unit-testable)
- Use os.Logger for debug logging

## Animation and Energy Pitfalls
- Don't render the moving lyrics with SwiftUI: laying out and redrawing text 120 times a second cost about 5x more CPU than moving ready-made pictures
- A line's rows are chosen once, at its boldest (`LyricsLayer.wrap`). Never wrap again when the weight changes: words would jump to another row in the middle of the animation
- Boldness grows with the movement, so the two changing lines are redrawn on the way, one per frame in turns. Draw in the screen's own pixel format: converting costs more than drawing
- In `LyricsLayer`, change layers only inside a CATransaction with actions disabled. Otherwise replaced lines fade out over the new ones
- `NSShadow` offset and blur are in pixels, not points: multiply by `contentsScale`
- Keep the display link paused while nothing moves
