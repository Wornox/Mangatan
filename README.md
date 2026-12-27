# Mangatan (personal fork)

This is a hobby project: a fork of
[1Selxo/Mangatan](https://github.com/1Selxo/Mangatan), which builds on
[Mangayomi](https://github.com/kodjodevf/mangayomi), changed for personal
use. It is an app for reading manga and novels, watching anime and learning
languages through dictionary lookup and OCR.

It is not the official Mangatan, and the upstream authors do not support it.
Report problems with this fork here, not upstream.

## Guides

**[All guides are in the `guides/` folder](guides/README.md):** every
function and how to set it up. Start with
[getting started](guides/getting-started.md).

## What this fork changes

- Device pairing for native sync, with a **Sync** button in the navigation,
  sync after reading, and an auto sync option of 1 minute.
- **Add source** button for synced titles whose extension is missing.
- Chapters listed first to last by default, and a **Current chapter** button.
- One-tap Jitendex, tap to look up and copy, and whole-sentence translation in
  the dictionary popup.
- Images load from sites that require a Referer, dropped connections are
  retried, and one failing page no longer loses a chapter download.
- Extensions such as Kavita load on Windows.
- A phone-like layout in narrow desktop windows.
- Its own Android app ID, so it installs next to Mangayomi.

## Builds

These are unfinished test builds for Windows (x64) and Android (arm64), on the
[test builds page](https://github.com/Wornox/Mangatan/releases/tag/preview).
See [how to get a build](guides/getting-started.md#get-a-build). Other platforms are not built
or tested here.

## Building it yourself

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(3.50.0) and the [Rust toolchain](https://www.rust-lang.org/tools/install).

```bash
git submodule update --init --recursive
flutter pub get
flutter run
```

After changing the Rust API, regenerate the bindings with
`flutter_rust_bridge_codegen generate`.

## Technical notes

Design and protocol documents are in [`docs/`](docs/).

## License

    Copyright 2023 Moustapha Kodjo Amadou

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, version 3 of the License.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
    GNU General Public License for more details.

## Disclaimer

The app does not host any content, and its developers are not affiliated with
any content provider.
