# TestFlight & App Store Submission Package

Everything in this repository is configured for **TestFlight** and **App Store** submission (opaque 1024×1024 RGB icon, `PrivacyInfo.xcprivacy` manifests for both `WhiteNoise` and `WhiteNoiseControls`, matching versions `1.0 (1)`, `ITSAppUsesNonExemptEncryption = false`, `UIBackgroundModes: audio`, `NSCameraUsageDescription`, `LSApplicationCategoryType`, and Release `dwarf-with-dsym` debug symbols).

## 1. Pre-Upload Checklist (One-Time in Xcode & App Store Connect)

1. **Choose unique Bundle IDs** (Apple requires globally unique reverse-DNS IDs owned by your team):
   - In [project.yml](../project.yml) (then run `xcodegen generate`) or Xcode Signing & Capabilities:
     - `WhiteNoise`: e.g. `com.<yourname>.whitenoise`
     - `WhiteNoiseControls`: e.g. `com.<yourname>.whitenoise.controls` (must be prefixed by the host app's Bundle ID)
   - In [WhiteNoiseControlWidget.swift](../WhiteNoiseControls/WhiteNoiseControlWidget.swift), update `static let kind` to match your prefix if desired.
2. **Select your Apple Developer Program Team** on **both** targets (`WhiteNoise` and `WhiteNoiseControls`) under **Signing & Capabilities** (Automatic Signing).
3. **Create the app record** in [App Store Connect](https://appstoreconnect.apple.com) using the matching Bundle ID.
4. **Host Privacy Policy & Support URLs**:
   - Edit the placeholder contact email in [docs/privacy.html](../docs/privacy.html) and [docs/support.html](../docs/support.html).
   - Enable GitHub Pages (pointing to `/docs`) or host those two static HTML files anywhere over HTTPS.
5. **Archive & Upload**:
   - In Xcode, set destination to **Any iOS Device (arm64)**.
   - Choose **Product → Archive**.
   - In Organizer, click **Distribute App → App Store Connect → Upload** (or run `xcodebuild -exportArchive` with [ExportOptions.plist](ExportOptions.plist) once signed with your team).
6. **TestFlight**:
   - After processing completes (~5–15 min), open **TestFlight** in App Store Connect.
   - Add yourself to an **Internal Testing** group (no review required) and verify on a real iPhone:
     - Locked-screen overnight background playback + Silent switch on
     - Incoming call interruption + headphone disconnect
     - Camera light sensor dimming & brightness restore + denying Camera permission (fallback)
     - Face-down proximity blackout while playing
     - Control Center / Lock Screen / Action Button toggle
     - iPhone Duo cover, book, and tabletop Flex Mode (if available)
7. **App Store Screenshots**:
   - Capture final submission screenshots using Simulator (`Cmd+S`) or physical device across required sizes (6.9" iPhone, 6.5"/6.3" iPhone, 13" iPad since `TARGETED_DEVICE_FAMILY = 1,2`).

---

## 2. Ready-to-Paste App Store Connect Metadata

### App Name (≤ 30 chars)
- **Primary:** `White Noise — Calm & Dark` (25 chars)
- **Alternatives:** `Pure White Noise: Sleep` (23 chars) · `White Noise: Just Play` (22 chars)

### Subtitle (≤ 30 chars)
`One button. No ads. Bedtime.` (28 chars)

### Promotional Text (≤ 170 chars)
`Free, ad-free white noise built for dark bedrooms. Adaptive low-blue amber screen, face-down blackout, iPhone Duo Flex Mode, and Control Center toggle.` (151 chars)

### Category
- **Primary:** Health & Fitness (`public.app-category.healthcare-and-fitness`)
- **Secondary:** Utilities

### Age Rating
- **4+** (No objectionable content, no web access, no ads, no user-generated content.)

### Keywords (≤ 100 chars, comma-separated, no spaces)
`sleep,sound,noise,machine,bedtime,focus,ambient,background,calm,night,amber,dark,duo,study,relax` (97 chars)

### Description
```text
One big play button. Zero ads. Zero subscriptions. Zero clutter.

White Noise is a quiet, dark-room white noise generator built for sleep, naps, and deep focus. Tap once and lock your phone — real-time synthesized stereo audio plays seamlessly in the background, even with your Silent switch on.

DESIGNED FOR DARK BEDROOMS
• Adaptive warm amber lighting: uses optional front-camera light metering (or iOS Auto-Brightness if you decline Camera access) to dim the screen and shift from golden yellow to low-blue candle amber in dark rooms.
• Restores your brightness automatically when you leave or lock the app, and yields whenever you adjust brightness manually.
• Face-down blackout: place your phone face-down while playing and the screen turns pure black.

BUILT FOR iPHONE & iPHONE DUO
• Native iPhone Duo Flex Mode keeps the Play button clear of the hinge and pairs it with a dim amber bedside clock in Book and Tabletop postures.
• Toggle playback without unlocking via Control Center, Lock Screen controls, or the Action Button.
• Full Lock Screen & AirPods playback controls, haptic feedback, VoiceOver support, Dynamic Type, and Reduce Motion support.

CLEAN, PRIVATE, REAL-TIME AUDIO
• Zero bundled loops, zero accounts, zero tracking, zero network requests.
• Stereo decorrelated white noise with gentle high-frequency smoothing and click-free fade-in/fade-out envelopes.
• Automatically pauses on headphone disconnect and handles calls and alarms cleanly.
```

### What's New (Version 1.0)
`Initial release: continuous background white noise, adaptive low-blue amber lighting, face-down blackout, Control Center / Lock Screen / Action Button toggle, and iPhone Duo Flex Mode.`

### App Privacy Questionnaire
- **Do you or your third-party partners collect data from this app?** → **No, we do not collect data from this app.**
- **Tracking:** **No** (matches `PrivacyInfo.xcprivacy` in both `WhiteNoise` and `WhiteNoiseControls`).

### Export Compliance
- **Uses non-exempt encryption?** → **No** (`ITSAppUsesNonExemptEncryption = false` set in both `Info.plist` files).

### Pricing
- **Free** ($0.00)

---

## 3. App Review Notes (Paste into App Store Connect)

```text
White Noise is a free, ad-free, offline white noise synthesizer with no accounts, purchases, or tracking.

• Background Audio (Guideline 2.5.4): Uses UIBackgroundModes "audio" with AVAudioSession.Category.playback so continuous synthesized white noise keeps playing when the device is locked or backgrounded. Lock Screen and Control Center controls are wired via MPRemoteCommandCenter and MPNowPlayingInfoCenter.

• Camera Usage (Guideline 5.1.1): The optional Camera permission is used solely to read auto-exposure telemetry (aperture, shutter duration, ISO) to estimate ambient room brightness and automatically dim/warm the UI for dark bedrooms. AVCaptureSession is configured with usesApplicationAudioSession = false, no audio input, and never records, saves, or transmits images or video. Denying Camera permission gracefully falls back to iOS Auto-Brightness (UIScreen.brightness).

• ControlWidget Extension: Embeds WhiteNoiseControls using AudioPlaybackIntent so users can toggle white noise from Control Center, the Lock Screen, or the Action Button without unlocking.

• Foldable Support: Supports iPhone Duo via UIHingeInteraction and GeometryProxy.reservedRegions(kind: .division) on iOS 27.1+ to keep controls clear of the hinge and display a dim bedside clock on the opposite pane.
```
