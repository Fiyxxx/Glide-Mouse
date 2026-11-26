<p align="center">
  <img src="docs/banner.png" alt="Glide-Mouse: three wheel clicks become one smooth glide" width="100%">
</p>

macOS only smooths scrolling for trackpads. A regular mouse wheel still jumps line by line. Glide-Mouse turns each wheel click into a smooth, eased glide, in every app.

Native Swift, no web view: about 300 KB on disk and 12 MB of memory. It does nothing between scrolls, so idle CPU is zero.

<img src="docs/screenshot.png" width="265" alt="The Glide-Mouse menu: Smooth Scrolling, Smoothness, Speed, Reverse Direction, Launch at Login">

## Install

1. Download `Glide-Mouse.zip` from the [latest release](https://github.com/Fiyxxx/Glide-Mouse/releases/latest), unzip it and drag **Glide-Mouse** into Applications.
2. Open it. macOS will say it can't verify the developer, because Glide-Mouse isn't signed with a paid Apple developer account. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.

   Or, from Terminal: `xattr -dr com.apple.quarantine /Applications/Glide-Mouse.app`
3. Turn on **Glide-Mouse** in **System Settings → Privacy & Security → Accessibility**. It starts smoothing straight away.

Requires macOS 14 or later. The binary is universal (Apple Silicon and Intel), but only Apple Silicon has been tested.

## Use

Glide-Mouse lives in the menu bar as a small mouse icon.

| item | what it does |
| --- | --- |
| Smooth Scrolling | switch smoothing on or off |
| Smoothness | **Snappy**, **Balanced** or **Silky**: how long a glide lasts |
| Speed | how far one wheel click scrolls, from 0.5× to 3× |
| Reverse Direction | flip the wheel direction |
| Launch at Login | on by default |

Your trackpad and Magic Mouse are left alone.

## How it works

An event tap catches the coarse wheel clicks and a critically damped spring turns them into pixel-level scroll events, one per display frame. The spring eases in and out, never overshoots, and keeps its speed continuous when you keep scrolling or reverse. The frame timer only exists while a glide is in flight.

The whole thing is about 300 lines in [`Sources/`](Sources).

## Build from source

Needs Xcode or the Xcode command line tools.

```sh
git clone https://github.com/Fiyxxx/Glide-Mouse.git
cd Glide-Mouse
./build.sh install   # build and copy to /Applications
```

`./build.sh` builds `build/Glide-Mouse.app`, `./build.sh test` runs the engine self-test, and `./build.sh zip` packs a release zip. Pushing a `v*` tag builds and publishes a release through GitHub Actions.

## License

MIT
