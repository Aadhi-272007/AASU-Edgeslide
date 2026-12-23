# EdgeSlide

**Control your Mac from the edges of your trackpad.**

EdgeSlide is a small menu bar app written in Swift. Slide a finger along an edge to change brightness or volume, or tap a corner to play, pause, mute and more.

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black)
![Language](https://img.shields.io/badge/swift-single%20file-orange)
![Status](https://img.shields.io/badge/status-early%20version-yellow)

## Features

- **Edge slides** for volume, brightness, keyboard backlight and seeking
- **Corner taps and three-finger tap** for quick actions
- **Native macOS HUD** for volume and screen brightness
- **Haptic feedback** with three strengths
- **Customisable** from the menu bar, with choices saved between launches
- **Start at login** option

## Default gestures

| Gesture | Action |
|---|---|
| Slide on left edge | Brightness |
| Slide on right edge | Volume |
| Slide on top edge | Seek (arrow keys) |
| Slide on bottom edge | Keyboard backlight |
| Tap top-left corner | Screenshot toolbar |
| Tap top-right corner | Mute |
| Tap bottom-left corner | Play / Pause |
| Tap bottom-right corner | Next track |
| Three-finger tap | Mute |

Corner and three-finger taps can also be set to Previous track, Lock screen, Spotlight, Mission Control or Off.

## Installation

You need a Mac with a trackpad, macOS 13 or later and Apple's command line tools.

```bash
xcode-select --install   # skip if already installed
git clone https://github.com/Aadhi-272007/AASU-Edgeslide.git
cd AASU-Edgeslide
sh build.sh
```

### Permissions

1. Open **System Settings → Privacy & Security → Accessibility**.
2. Turn on **EdgeSlide**.
3. If macOS asks, also allow it under **Input Monitoring**.
4. Quit EdgeSlide and open it again.

The build script resets the Accessibility permission, so grant it again after every rebuild.

## Usage

Click the **◧** icon in the menu bar to enable or disable gestures, assign actions, and set haptic strength, edge width and sensitivity.

## How it works

| Part | Used for |
|---|---|
| `MultitouchSupport` (private) | Reading finger positions and haptics |
| System media key events | Volume, brightness, mute and playback |
| `CoreBrightness` (private) | Keyboard backlight |
| `CGEvent` | Seeking and shortcuts |
| `SMAppService` | Start at login |

## Troubleshooting

| Problem | Try this |
|---|---|
| No gestures work | Remove EdgeSlide from Accessibility, add it again and reopen |
| Seek does nothing | Click the video player first so it is in front |
| Corner tap also clicks | Turn off "Tap to click" in Trackpad settings |
| Keyboard light changes back | Turn off automatic keyboard brightness |

## Limitations

- It uses private Apple frameworks, so a macOS update could break it.
- It is not suitable for the Mac App Store.
- Brightness keys usually don't control non-Apple external monitors.
- Keyboard backlight changes don't show a system HUD.

## Project structure

```
main.swift   the whole app
build.sh     builds, signs and opens EdgeSlide.app
```

## Author

[Aadhi](https://github.com/Aadhi-272007)
