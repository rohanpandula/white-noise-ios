[![White Noise — One button. Zero blue light.](docs/white-noise.svg)](https://rohanpandula.github.io/white-noise-ios/support.html)

**White Noise plays continuous background audio from one big button without ads or accounts.** It dims the screen and shifts from warm gold to low-blue candle amber as the room gets dark, keeps controls off the hinge on iPhone Duo, and blacks out the display when you set the phone face-down.

[Privacy policy](https://rohanpandula.github.io/white-noise-ios/privacy.html) · [Support](https://rohanpandula.github.io/white-noise-ios/support.html) · [App Store checklist](AppStore/APP_STORE_METADATA.md) · [Build from source](#build-from-source)

iOS 18+ · iPhone, iPhone Duo (iOS 27.1), and iPad · Free, zero ads, offline · No account or tracking

<p align="center">
  <img src="docs/screens/dark-playing.png" width="30%" alt="White Noise playing in dark mode with warm candle-amber glow">
  <img src="docs/screens/bright-idle.png" width="30%" alt="White Noise idle in bright light with warm golden palette">
  <img src="docs/screens/duo-tabletop.png" width="30%" alt="White Noise on iPhone Duo in tabletop Flex Mode with bedside clock above and play button below">
</p>

<p align="center"><sub>Simulator previews · <a href="docs/screens/">Screen gallery</a> · <a href="docs/screens/duo-book.png">iPhone Duo book mode</a> · <a href="docs/screens/ipad-book.png">iPad split view</a></sub></p>

## What it does

- **Plays through lock screen and mute.** Background audio uses `UIBackgroundModes: audio` and `AVAudioSession.Category.playback`, so noise keeps running when locked, backgrounded, or switched to Silent.
- **Dims and warms with the room.** Optional front-camera exposure metering adjusts hardware brightness and shifts the palette from warm gold to candle amber. Denying Camera permission falls back to iOS Auto-Brightness.
- **Stays off the iPhone Duo crease.** On iOS 27.1+, the Play button shifts cleanly to one pane while a dim amber bedside clock sits on the opposite half.
- **Goes pure black face-down.** Placing the phone face-down while playing covers the display with `#000000` OLED black.
- **Toggles without unlocking.** Control Center, Lock Screen, and Action Button shortcuts run through `AudioPlaybackIntent` (`WhiteNoiseControls`).

## Adaptive light and blue-light reduction

Every surface, ring, glyph, and label keeps the blue channel below green and green below red while holding WCAG AA contrast (at least 4.5:1) across the full range.

| Room lighting | Screen brightness | Palette |
| --- | --- | --- |
| Pitch dark | `1%` | Candle amber `#E89E21` on `#090602` |
| Dim lamp | `~10%` | Warm amber interpolated smoothly with EMA smoothing |
| Indoor / bright | never brighter than your starting level (up to `70%`) | Warm gold `#FAD157` on `#130E05` |

- **Respects manual overrides.** Opening Control Center moves the scene to `.inactive`, where brightness observation stays active. If you drag the brightness slider yourself, White Noise stops overwriting it and leaves your chosen level alone on exit.
- **Restores brightness on exit.** When you lock the phone or leave the app without overriding brightness, White Noise restores the previous system brightness.
- **Zero-loop fallback.** If Camera permission is denied, restricted, or interrupted, White Noise relinquishes brightness control and tracks `UIScreen.brightness` without writing back to it.

<details>
<summary>Camera, orientation, and privacy details</summary>

- `CameraAmbientLightSensor` uses the front camera only (`usesApplicationAudioSession = false`, `automaticallyConfiguresApplicationAudioSession = false`, no audio input), throttled to ~0.4 s between exposure reads. No frames are ever saved or transmitted.
- Camera metering stops immediately on `.background`. If a call or app switch interrupts the session, status drops to `.fallbackScreenBrightness` until the interruption ends.
- `FaceDownBlackoutController` checks `UIDevice.current.orientation == .faceDown` only while audio is playing in the foreground.
- All audio is synthesized on-device with zero network requests. Read the [Privacy Policy](docs/privacy.html) or tap **Privacy** in the app.

</details>

## iPhone Duo and Flex Mode

White Noise reads `UIHingeInteraction` and `GeometryProxy.reservedRegions(kind: .division)` on iOS 27.1+ and keeps `WhiteNoiseEngine` at the app root so folding or unfolding never drops a sample.

| Posture | Layout |
| --- | --- |
| Cover screen / standard iPhone | Single centered Play/Pause button with the ambient glow centered inside the safe area (clear of the Duo vertical status rail). |
| Book (vertical hinge) | Dim amber bedside clock on the left pane, Play/Pause button on the right pane. |
| Tabletop (horizontal hinge) | Dim amber bedside clock on the angled upper half, Play/Pause button on the flat lower half. |

## How the audio stays clean

- **Decorrelated stereo noise.** Two independent `XorShift64*` generators average three uniform samples per channel through a 10 kHz one-pole low-pass filter at `-17 dBFS` headroom ([NoiseDSP.swift](WhiteNoise/Audio/NoiseDSP.swift)).
- **Lock-free render thread.** Audio generation allocates zero memory and takes zero locks on CoreAudio's real-time thread, passing target gain through relaxed C11 atomics ([WhiteNoise-Bridging-Header.h](WhiteNoise/App/WhiteNoise-Bridging-Header.h)).
- **Click-free transitions.** Play fades in over 300 ms and pause fades out over 250 ms with a smoothstep envelope. Headphone disconnects stop immediately and clear pending interruption-resume state ([WhiteNoiseEngine.swift](WhiteNoise/Audio/WhiteNoiseEngine.swift), [WhiteNoiseEngineTests.swift](WhiteNoiseTests/WhiteNoiseEngineTests.swift)).
- **System playback controls.** Lock Screen, AirPods, Control Center, and Action Button actions wire into `MPRemoteCommandCenter`, `MPNowPlayingInfoCenter`, and `AudioPlaybackIntent` ([NowPlayingManaging.swift](WhiteNoise/Audio/NowPlayingManaging.swift), [WhiteNoiseIntents.swift](WhiteNoise/Intents/WhiteNoiseIntents.swift)). Playback failures propagate out of the intent instead of reporting silent success.

## Troubleshooting

| Issue | What to check |
| --- | --- |
| Green camera dot appears while open | Expected while optional front-camera light metering runs on screen. Deny Camera access in **Settings → Apps → White Noise** to use iOS Auto-Brightness instead. |
| Screen stops auto-dimming after moving the slider | Dragging Control Center brightness triggers manual override for that foreground session. Return home and reopen the app to resume adaptive dimming. |
| Audio pauses when removing AirPods or headphones | Intentional so noise does not spill out of the speaker. Tap Play or use Control Center to resume. |
| Control Center button does not appear | Open the app once after installing, then add **White Noise** from the Control Center gallery or assign **Toggle White Noise** to the Action Button. |
| Build fails on Xcode 16 or earlier | iPhone Duo APIs (`UIHingeInteraction`, `reservedRegions`) require Xcode 27.1+ with the iOS 27.1 SDK. |

## Build from source

Requires **Xcode 27.1+** (iOS 27.1 SDK) and targets **iOS 18.0+**. [XcodeGen](https://github.com/yonaskolb/XcodeGen) is only needed if you edit `project.yml`.

```sh
git clone https://github.com/rohanpandula/white-noise-ios.git
cd white-noise-ios
open WhiteNoise.xcodeproj
```

To run the full unit test suite (40 tests across DSP, audio lifecycle, light adaptation, WCAG contrast, face-down blackout, and Duo posture):

```sh
xcodebuild test \
  -project WhiteNoise.xcodeproj \
  -scheme WhiteNoise \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  CODE_SIGNING_ALLOWED=NO
```

To regenerate the Xcode project after changing `project.yml`:

```sh
xcodegen generate
```

For TestFlight uploads, App Store Connect metadata, Review Notes, and signing setup, see [AppStore/APP_STORE_METADATA.md](AppStore/APP_STORE_METADATA.md). Static privacy and support pages live in [docs/privacy.html](docs/privacy.html) and [docs/support.html](docs/support.html).
