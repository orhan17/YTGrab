# Contributing to YTGrab

Thanks for wanting to help! YTGrab is a small app and should stay small: one job, done well.

## Reporting a bug

Open an [issue](https://github.com/orhan17/YTGrab/issues) and include:

- your macOS version and Mac (Apple Silicon or Intel);
- the output of `yt-dlp --version` and `ffmpeg -version | head -1`;
- what you did, what you expected and what happened;
- the lines for that download from `~/Library/Logs/ytgrab.log` (the **Log** button opens it).
  Remove links to private videos before posting.

Most "it stopped downloading" reports are fixed by `brew upgrade yt-dlp`, so please try that first.

## Suggesting a feature

Open an issue before writing a large change, so we can agree on the idea first. Small fixes can go
straight to a pull request.

YTGrab is for downloading your own videos or videos you have permission to download. Changes aimed
at getting around DRM, paywalls or other access controls won't be accepted.

## Setting up

You need macOS 13 or later and the Command Line Tools (`xcode-select --install`); full Xcode is optional.

```bash
brew install yt-dlp ffmpeg
git clone https://github.com/orhan17/YTGrab.git
cd YTGrab
./test.sh              # run the tests
./build.sh --install   # build, copy to /Applications and launch
```

You can also open `Package.swift` in Xcode.

## Where things live

- `Resources/ytgrab` - the bash engine. Anything about how files are downloaded, named or
  converted belongs here. It must stay compatible with the bash 3.2 that ships with macOS.
- `Sources/YTGrabCore` - pure logic with tests: link parsing, output parsing and drive cleaning.
  `ytgrab clean` runs the app's own binary (`YTGrab clean …`), so Terminal and the app clean
  drives with the same code. Test cleaning changes on a real FAT or exFAT drive or disk image,
  not only on the Mac's disk: APFS behaves differently (see the pitfalls in the README).
- `Sources/YTGrab` - the menu bar app (SwiftUI).
- `Resources/*.lproj` - translations.

The script and the app talk through a few output lines (`File: …`, `ERROR: …`,
`--- sign-in needed…`, `Already on the drive: …`, `Playlist: N downloaded, N already on the drive,
N failed`) and yt-dlp's own `[download]` (including `Downloading playlist:` and `Downloading item N
of N`), `[ExtractAudio]` and `[Merger]` lines.
If you change one side, update `Output.swift` and its tests.

The link rules exist twice, as sed in `Resources/ytgrab` and in `Links.swift`. Keep them in sync.
The title rules are Python regexes that yt-dlp runs; try a change on real titles before sending it.

## Making a change

- Keep pull requests focused: one fix or feature per pull request.
- Add or update tests in `Tests/YTGrabCoreTests` for changes in `YTGrabCore`, and run `./test.sh`.
- Try the change in the real app with `./build.sh --install`, ideally with a USB drive too.
- Follow the style of the surrounding code. Comments explain *why* something non-obvious is done,
  not what the code does.
- Write commit messages in English, in the imperative mood: "Add a retry for …", not "Added …".
- If the panel looks different, update the screenshot with `./scripts/snapshot.sh`.

## Translations

The interface is written in English; the English text is the key. To add a language:

1. Copy `Resources/ru.lproj` to `Resources/<code>.lproj` (for example `de.lproj`) and translate
   the right-hand side of every line in `Localizable.strings` and `InfoPlist.strings`.
2. Add the code to `CFBundleLocalizations` in `Resources/Info.plist` and to the `cp -R` line in `build.sh`.
3. Check it with `build/YTGrab.app/Contents/MacOS/YTGrab -AppleLanguages '(de)'`.

When you add a new string to the interface, add it to every `Localizable.strings` file as well.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
