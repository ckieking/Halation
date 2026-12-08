# Halation

<p align="center">
  <b>English</b> &nbsp;|&nbsp;
  <a href="README.zh-TW.md">繁體中文</a>
</p>

> A retro film camera app designed for iOS, bringing real-time film color previews, tactile camera controls, and direct photo library saving.
>
> **Version:** `0.1.0 Beta`

---

## Features

### 1. Real-Time Film Camera & Presets
- **Live Viewfinder Preview**: Preview film tones, grain, and framing directly in the viewfinder before pressing the shutter.
- **Four Film Presets**: Includes `Cine 800T`, `Daylight 400`, `Emerald 200`, and `Mono 400` covering tungsten night scenes, warm daylight, crisp outdoor tones, and monochrome photography.
- **Aspect Ratios & Date Stamp**: Switch between `3:2`, `4:3`, `1:1`, and `16:9` framing, toggle composition grid lines, and optionally print a classic amber date stamp onto the corner of captured photos.

### 2. Tactile Controls & Optional Tuning
- **Quick-Access Shooting Controls**: Adjust flash mode (`Auto` / `On` / `Off`), exposure compensation (`-2.0` to `+2.0 EV`), tap-to-focus, and film presets directly from the camera body.
- **Haptic Feedback**: Physical-style shutter click and dial detent feedback powered by iOS haptics.
- **Expandable Tuning Panel**: Keep the main screen clean for point-and-shoot use, or open the tuning drawer to adjust glow, grain, vignette, color fringing, and light leaks with one-tap reset.

### 3. Photo Library & Privacy
- **Direct Saving & In-App Gallery**: Captured photos are saved directly to a dedicated `Halation` album in your system Photos library and can be viewed, shared, or deleted from the corner gallery button.
- **Limited Access Support**: Works smoothly even when you only grant access to selected photos in iOS.
- **Minimal Permissions**: Requests only Camera and Photo Library access—no microphone, location tracking, or analytics.

---

## 🛠️ Build & Packaging Guide

The project uses **XcodeGen (`project.yml`)** and **GitHub Actions** CI workflows to generate the Xcode project and run builds and tests.

### Method A: Build via GitHub Actions (Recommended, no local Mac needed)
1. Fork or push this repository to GitHub.
2. Open the **Actions** tab in your GitHub repository.
3. Wait for or manually trigger the **iOS CI** workflow (`xcode-27` / macOS 27) to generate the project, build the app, and run unit tests.

### Method B: Build Locally on macOS with Xcode
```bash
# Install xcodegen (if not already installed)
brew install xcodegen

# Generate Xcode project
xcodegen generate

# Open project in Xcode for debugging or device installation
open Halation.xcodeproj
```

---

## Project Structure

```text
Halation/
├── Halation/
│   ├── App/                 # App entry point and privacy manifest
│   ├── CameraCore/          # Camera session, permissions, and photo library service
│   ├── FilterEngine/        # Film presets, 3D LUT loader, Metal filters, and date stamp
│   ├── RetroUI/             # Camera body layout, dials, shutter button, and tuning drawer
│   └── Resources/           # Bundled .cube film LUTs
├── HalationTests/           # Unit tests for filters, permissions, and UI components
├── project.yml              # XcodeGen configuration
└── .github/workflows/       # macOS 27 CI workflow
```

---

## License

This project is licensed under the **Mozilla Public License 2.0 (MPL-2.0)**. See [LICENSE](LICENSE) and [NOTICE](NOTICE) for details.
