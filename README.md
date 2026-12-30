# ShyPageDots17

Hides the page dots on the Home Screen until you need them, for jailbroken iPhones on iOS 17 (rootless).

Swipe between pages and the dots fade in. Stop, and they fade out again. They stay hidden after you unlock or leave an app.

## Features

- Smooth fade in and out, with adjustable delay and duration
- Hides the Search button that shares its place with the dots, or keeps it if you prefer. Swiping down still opens Spotlight.
- Works in open folders too (optional)
- Dots stay visible while you edit the Home Screen
- Changes apply without a respring

## Compatibility

| | |
| --- | --- |
| iOS | 17.x (developed for 17.2.1) |
| Jailbreak | Rootless, e.g. Dopamine |
| Architectures | arm64, arm64e |

## Installation

1. Download the `.deb` from the Releases page and install it with Sileo, Zebra or Filza. ElleKit and PreferenceLoader are required.
2. Respring, then open **Settings → ShyPageDots17**.

## Building

Builds are started by hand; pushing changes does not trigger anything.

1. Open **Actions → Build and Release → Run workflow**.
2. Enter a new version, or leave it blank to use the one in `control`.
3. The workflow builds the package and publishes it as a release.

To build locally, use Theos on macOS with Xcode and the iOS 16.5 SDK: `make package`.

## Credits

Made by [K11n08s](https://github.com/K11n08s). An earlier tweak was used for the idea only; the code and artwork here are new.

## License

[MIT](LICENSE)
