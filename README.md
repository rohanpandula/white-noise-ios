# White Noise

A free, zero-ads, zero-dependency iOS white noise app designed for bedtime: one big tactile play button and reliable background playback.

## Features

- **Continuous background playback**: Continues playing when locked, backgrounded, or with the Ring/Silent switch on (`UIBackgroundModes: audio`, `AVAudioSession.Category.playback`).
- **Lock Screen & Control Center integration**: Play/Pause via `MPRemoteCommandCenter` and live-stream metadata via `MPNowPlayingInfoCenter`.
- **Real-time synthesized audio**: Zero bundled audio loops or network requests. Dual decorrelated `XorShift64*` PRNG stereo white noise with gentle 10 kHz low-pass smoothing, comfortable headroom (`-17 dBFS` RMS target), and smooth click-free fade-in/fade-out envelopes.
- **No ads, no tracking, no clutter**: One big button, dark OLED-friendly palette, haptic press feedback, and full VoiceOver / Reduce Motion support.
- **System-event resilient**: Handles audio interruptions (calls, alarms), headphone disconnects, route/configuration changes, and media services resets.

## Requirements

- Xcode 16+ (tested with Xcode 27.1 / iOS 27.1 SDK)
- iOS 17.0+
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) if regenerating `WhiteNoise.xcodeproj` from `project.yml`

## Build & Run on iPhone

1. Open `WhiteNoise.xcodeproj` in Xcode.
2. Select the **WhiteNoise** target → **Signing & Capabilities** → choose your **Team** (a free personal Apple ID team works).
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
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO
```
