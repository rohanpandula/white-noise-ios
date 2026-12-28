# White Noise

A free, zero-ads, zero-dependency iOS white noise app designed for bedtime: one big tactile play button, adaptive low-blue warm amber lighting, native **iPhone Duo** foldable support, and reliable background playback.

## Features

- **Continuous background playback**: Keeps playing when locked, backgrounded, or with the Ring/Silent switch on (`UIBackgroundModes: audio`, `AVAudioSession.Category.playback`).
- **Lock Screen, Control Center & Action Button**: Play/Pause via `MPRemoteCommandCenter` / `MPNowPlayingInfoCenter`, plus a `ControlWidget` extension (`WhiteNoiseControls`) and `AudioPlaybackIntent` shortcuts (`Toggle`, `Play`, `Stop`) so you can start or pause without unlocking.
- **Adaptive ambient light & low-blue amber palette**: Uses front-camera exposure metering (video-only, `usesApplicationAudioSession = false`, never saves frames or interrupts audio) with seamless auto-fallback to iOS Auto-Brightness (`UIScreen.brightness`). Restores your brightness on exit/lock, yields to manual Control Center changes, and shifts smoothly between candle amber in dark rooms and warm golden yellow in bright rooms while keeping blue suppressed and WCAG AA contrast ≥ 4.5:1.
- **Face-down blackout**: Automatically blacks out the screen to pure OLED black when the phone is placed face-down while playing (`UIDevice` proximity monitoring).
- **iPhone Duo HIG (iOS 27.1)**: Observes `UIHingeInteraction` and `GeometryProxy.reservedRegions(kind: .division)` so the big Play button never sits across the crease:
  - *Cover screen / standard iPhone*: Centered single-pane big Play/Pause button.
  - *Book mode (vertical hinge)*: Dim amber bedside clock on the left pane, big Play/Pause button on the right pane.
  - *Tabletop / Nightstand Flex Mode (horizontal hinge)*: Dim amber bedside clock on the angled upper half, big Play/Pause button on the flat lower half.
- **Real-time synthesized audio**: Zero bundled audio loops or network requests. Dual decorrelated `XorShift64*` PRNG stereo white noise with gentle 10 kHz low-pass smoothing, comfortable headroom (`-17 dBFS` RMS target), click-free fade-in/fade-out envelopes, and lock-free atomic gain handoff.
- **System-event resilient**: Handles interruptions (calls, alarms), immediate stop on headphone disconnect, engine configuration changes, fade-out races, and media services resets.

## Requirements

- Xcode 27.1+ (required for iOS 27.1 iPhone Duo APIs: `UIHingeInteraction` and `GeometryProxy.reservedRegions`)
- iOS 18.0+ (iPhone Duo foldable APIs guarded with `if #available(iOS 27.1, *)`)
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) if regenerating `WhiteNoise.xcodeproj` from `project.yml`

## Build & Run on iPhone

1. Open `WhiteNoise.xcodeproj` in Xcode.
2. Select both **WhiteNoise** and **WhiteNoiseControls** targets → **Signing & Capabilities** → choose your **Team** (a free personal Apple ID team works; no paid App Group entitlement required).
3. Connect your iPhone, select it as the run destination, and press **Run** (`⌘R`).

To regenerate the Xcode project after editing `project.yml`:

```bash
xcodegen generate
```

## Run Unit Tests

```bash
xcodebuild test \
  -project WhiteNoise.xcodeproj \
  -scheme WhiteNoise \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  CODE_SIGNING_ALLOWED=NO
```

## TestFlight & App Store Submission

See [AppStore/APP_STORE_METADATA.md](AppStore/APP_STORE_METADATA.md) for the step-by-step release checklist, ready-to-paste App Store Connect copy, and App Review notes. Static Privacy Policy and Support pages live in [docs/privacy.html](docs/privacy.html) and [docs/support.html](docs/support.html).
