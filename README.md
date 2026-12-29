<img src="Design/Brand/FLOW-Icon.png" alt="FLOW icon" width="96">

# FLOW

*Make your Mac flow.*

FLOW turns the edges of your MacBook trackpad into controls. Slide along an edge to change volume, brightness, keyboard light, microphone level or screen warmth. Switch tracks, apps and desktops, or double-tap a corner to mute. The trackpad taps back so you can feel each step.

It lives in the menu bar, works offline and is free and open source.

**[Download the latest release](https://github.com/vishalbg02/flow-gestures/releases/latest)** · [User guide](Documentation/Guide.md) · [What’s new](CHANGELOG.md) · [Report a bug](https://github.com/vishalbg02/flow-gestures/issues/new?template=bug.yml)

<img src="Documentation/Images/Controls.png" alt="FLOW Controls with a trackpad map, brightness, sound, playback and Quick Tools" width="820">

## What you need

- A MacBook with Apple silicon and its built-in trackpad
- macOS 15 or later

FLOW is developed and tested on one MacBook Air with macOS 27. Magic Trackpad and external monitor support are included but have not been tried on real devices. Intel Macs are not supported. A Windows version is planned.

## Install

1. Download `FLOW-<version>-macos-arm64.zip` from [Releases](https://github.com/vishalbg02/flow-gestures/releases/latest) and open it.
2. Move **FLOW** to your Applications folder and open it.
3. macOS blocks it the first time, because this build is not notarized by Apple. If you trust it, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

Prefer to check it yourself? Every release has its source and checksums, and [building it](#build-from-source) takes a few minutes.

## Start

Click **Try right edge** to practice without changing anything on your Mac. Then click **Turn on gestures**.

| Edge | Default | How |
| --- | --- | --- |
| Right | Volume | Touch the edge, move in 1–2 cm, slide up or down |
| Left | Brightness | The same, from the left |
| Top | Quick Tools | Hold Option, move in, slide left or right |
| Bottom | Previous or next track | Hold Option, move in, slide left or right |
| Top-right corner | Mute | Hold Option and double-tap |
| Bottom center | Play or pause | Hold Option and double-tap |

Prefer a plain slide along the edge with no key? Turn on **Easy** in Gestures. It is quicker, but pointing near an edge can start it by accident.

## What it does

- **Slides** for volume, screen and keyboard brightness, microphone level, screen warmth, tracks, 15-second skips, apps, tabs, desktops, windows, zoom, undo, your own keys and Apple Shortcuts
- **Double taps** in nine places, with actions such as mute, screenshot, Mission Control, keep awake and lock
- **Haptics** on every gesture: Off, Light, Medium or Strong
- **Profiles** that change the gestures for one app or turn them off there
- **Quick Tools**, a small picker for your favorite apps, links and Shortcuts
- **Practice** that shows why a gesture did or didn’t match

<img src="Documentation/Images/Menu.png" alt="The FLOW menu with its Controls, Gestures and Feel tabs" width="820">

<img src="Documentation/Images/Gestures.png" alt="FLOW Gestures in light mode with numbered steps" width="820">

<img src="Documentation/Images/Levels.png" alt="On-screen volume, brightness and message displays" width="820">

## Privacy

FLOW has no account, no analytics and no ads. Settings stay on your Mac. It contacts GitHub only when you check for updates, or once a day if you turn that on.

Most of FLOW needs no permission. Only gestures that press keys, switch desktops or tabs, move windows or lock the screen do, and FLOW never asks by itself. The [guide](Documentation/Guide.md#permission) explains how to allow it.

## Good to know

- FLOW reads the trackpad through private macOS frameworks, because Apple offers no public way to do it. A macOS update can break gestures until FLOW is updated.
- Use only one trackpad edge app at a time. Two apps react to the same touch.
- Quitting FLOW stops your gestures. Close the window instead to keep it running.

## Build from source

You need Xcode with Swift 6.

```sh
git clone https://github.com/vishalbg02/flow-gestures.git
cd flow-gestures
swift test
./Scripts/build.sh
open .build/FLOW.app
```

## Help and contributing

Choose **Help → FLOW Help & Feedback** in the app for offline answers. On GitHub you can [report a bug](https://github.com/vishalbg02/flow-gestures/issues/new?template=bug.yml), [request a feature](https://github.com/vishalbg02/flow-gestures/issues/new?template=feature.yml) or [ask for help](https://github.com/vishalbg02/flow-gestures/issues/new?template=feedback.yml). Issues are public, so leave private details out. For a security problem, follow the [security policy](SECURITY.md).

To work on FLOW, read the [contribution guide](CONTRIBUTING.md), the [source inventory](Documentation/Planning/Source-Inventory.md) and the [visual style](Documentation/Planning/Visual-Style.md). Earlier designs and test reports, some of which mention local files that are not published, are in the [preview archive](Documentation/Native-Preview/README.md) and the [trackpad lab](TrackpadLab/README.md).

## License

[MIT](LICENSE). Third-party notices are in [NOTICE.md](NOTICE.md).
