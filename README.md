<div align="center">

<img src="docs/images/icon.png" width="128" alt="Glowzy icon">

# Glowzy

**Hangs garlands on your windows, the Dock and the menu bar.**

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-dark.png">
  <img src="docs/images/overview-light.png" alt="Two overlapping windows: tinsel with baubles on the one behind, a string of colored bulbs on the one in front">
</picture>

English · [Русский](README.ru.md)

</div>

Glowzy is a native macOS app with no third-party dependencies. The bulbs hang on physical strings: move the pointer
through them and they swing, bounce and pull the strand along. It makes no network requests and never records the
screen. The interface is available in English and Russian.

## Features

### Three surfaces

Decorate the windows of all apps or only the ones you choose, the Dock on any side of the screen, and the menu bar.
Each surface has its own look, on every connected display.

The number of bulbs, the fastenings and the sag follow the size of the window. On the Dock, magnified icons lift the
wire.

### Themes and colors

Pick one of eight ready-made themes from the gallery, or mix your own from strands, bulbs, colors and light effects.
**Apply Everywhere** gives every surface the same look. There are twelve palettes and a custom one shared by all
surfaces.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/themes-dark.png">
  <img src="docs/images/themes-light.png" alt="Four of the themes: Classic garland with colored bulbs, New Year tinsel with baubles, Frosty stars, and Valentine&#39;s Day with hearts">
</picture>

### Live preview

The preview stays at the top of the settings window and shows every change at once. Move the pointer across the preview
to push the bulbs.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
  <img src="docs/images/settings-light.png" alt="Settings of the menu bar decoration: a preview above the gallery of eight themes and the pictures of strands and ornaments">
</picture>

### Stays out of the way

- Clicks pass through, and windows in front cover the garland.
- Decorations hide in full screen, during sleep and when the screen is locked.
- Reduce Motion keeps the lights steady, Reduce Transparency removes the glow, and Low Power Mode halves the animation
  rate.

## Installation

1. Download the `.dmg` from [Releases](../../releases), or [build it yourself](#building).
2. Open it and drag Glowzy to Applications.
3. Launch Glowzy, pick a theme and choose what to decorate.

Glowzy lives in the menu bar and keeps running when you close its window. Once something is decorated, it starts
quietly, without opening the window. To reach the settings, use the garland icon in the menu bar or open the app again.

### Permissions

| Surface | Accessibility permission |
| --- | :---: |
| Menu bar | Not needed |
| Windows, Dock | **System Settings → Privacy & Security → Accessibility** |

The permission is used to find the windows and the Dock and to read their positions. Window titles and contents are not
read. Glowzy also reads the names of running apps, to offer them in the list of apps to decorate, and the position of
the pointer, so that it can push the bulbs. It does not record clicks, the keyboard or the screen.

Settings are stored in `~/Library/Application Support/Glowzy/settings.json`. If the file cannot be read, Glowzy starts
with the defaults and keeps the original next to the new one.

## Usage examples

**Decorate only some apps.** Open **Windows** and set **Show the garland in** to **Selected apps only**. Then pick the
apps from **Add App**.

**Dress up for a holiday.** Open the settings, pick a theme such as **New Year tinsel** or **Valentine's Day**, and press
**Apply Everywhere** to use it on all surfaces. Then adjust anything you like.

**Take a break.** Click the garland icon in the menu bar and turn off **Show decorations**. The same menu switches single
surfaces and stops the animation with **Animate lights**.

| Shortcut | Action |
| --- | --- |
| <kbd>⌘</kbd><kbd>,</kbd> | Open the settings |
| <kbd>⌘</kbd><kbd>Z</kbd> | Undo a change |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>Z</kbd> | Redo a change |

## Limitations

- macOS has no public way to attach a panel to a window of another app, so a garland can trail a fast-moving window by
  a frame. [How motion is synchronized](docs/motion-synchronization.md) explains the approach.
- Windows in front are treated as rectangles: rounded corners and transparency are not followed.
- A borderless window that covers the whole display counts as full screen.

## Building

You need Xcode 27. Open `Glowzy.xcodeproj` and run the **Glowzy** scheme, or build a universal disk image:

```bash
scripts/build-release.sh   # build/Release/Glowzy-<version>.dmg
```

Run the tests:

```bash
xcodebuild -project Glowzy.xcodeproj -scheme Glowzy -destination 'platform=macOS' test
```

### Signing and notarization

By default the image is signed ad hoc, which is fine for your own Mac. To distribute it without a macOS warning you
need an Apple Developer account. Save the notarization credentials in the keychain once:

```bash
xcrun notarytool store-credentials glowzy
```

Then pass your certificate and the profile name:

```bash
SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=glowzy scripts/build-release.sh --notarize
```

## Project structure

| Folder | Contents |
| --- | --- |
| `Models` | Decorations, settings, layout and screen geometry |
| `Engine` | Cable and pendant physics, pointer collisions |
| `Rendering` | The SpriteKit scene and the transparent panels |
| `Styles`, `Themes` | Bulbs, strands, palettes, light effects and themes |
| `Surfaces` | How windows, the Dock and the menu bar are found |
| `Services` | App state, storage, desktop tracking |
| `Views` | The settings window |

New bulbs, strands, palettes, themes and surfaces are welcome and usually take one file and one line of registration.
See [Creating a style](docs/creating-a-style.md).

## License

Copyright © 2026 immaeat. Glowzy is released under the [GNU General Public License v3.0](LICENSE): you may use, change
and share it, but if you distribute a modified version, you must publish its source under the same license.
