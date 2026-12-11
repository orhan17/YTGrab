<p align="center"><img src="docs/icon.png" width="128" alt="YTGrab icon"></p>

# YTGrab

**Download your own YouTube videos as MP3 or MP4 from the menu bar - one link or a whole batch, straight to a USB drive.**

YTGrab is a tiny, free menu bar app for macOS. Paste links to your videos or a whole playlist, pick
MP3 or video and a folder - a USB stick works too - and it downloads several at once, with progress
for every link. Songs get clean names and tags and the same loudness, and what is already on the
stick is skipped. When you are done, it cleans the junk files macOS leaves on USB drives and puts the
folders in A-Z order, so a car stereo shows only your tracks, in order. Under the hood it is a friendly front end for [yt-dlp](https://github.com/yt-dlp/yt-dlp)
and [ffmpeg](https://ffmpeg.org).

<p align="center"><img src="docs/panel.png" width="400" alt="YTGrab panel with a batch of downloads"></p>

> YTGrab is meant for videos you own or have permission to download. Please respect YouTube's
> Terms of Service and other people's copyright.

## Install

Works on macOS 13 Ventura or later, Apple Silicon or Intel. No coding needed.

### 1. Install the dependencies

YTGrab needs two free command line tools, **yt-dlp** and **ffmpeg**. The easiest way to get them is
[Homebrew](https://brew.sh). Open **Terminal** (press ⌘Space, type "Terminal") and run:

```bash
brew install yt-dlp ffmpeg
```

No Homebrew yet? Install it first with the one-line command on [brew.sh](https://brew.sh).
If a tool is missing, YTGrab says so in its panel and shows this command with a **Copy** button.

### 2. Install YTGrab: one command

Paste this line into Terminal and press Return:

```bash
curl -fsSL https://github.com/orhan17/YTGrab/releases/latest/download/YTGrab.zip -o /tmp/YTGrab.zip && { pkill -x YTGrab; sleep 1; rm -rf /Applications/YTGrab.app; ditto -x -k /tmp/YTGrab.zip /Applications && open /Applications/YTGrab.app; }
```

It downloads the latest release into Applications and opens it. Run the same line later to update.
There is no "could not verify" warning this way: macOS shows it for files that a browser downloaded,
and a download made in Terminal is not marked like that.

### Or download it

1. **Download** `YTGrab.dmg` from the [latest release](https://github.com/orhan17/YTGrab/releases/latest),
   open it and **drag YTGrab into Applications**.
2. **Open it.** The first time, macOS says it could not verify the app: the app is free and
   not registered with Apple, which costs developers $99 a year. Click **Done**, then go to
   **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to
   YTGrab, and confirm with your password or Touch ID. This is needed only once.

If macOS says the app "is damaged and can't be opened", run
`xattr -dr com.apple.quarantine /Applications/YTGrab.app` in Terminal, then open the app again.

**To uninstall:** click the YTGrab icon → **Quit**, then move YTGrab from Applications to the Trash.

## How to use

1. Click the **⬇︎ icon** in the menu bar. On a MacBook with a notch, new icons may hide behind the
   notch or under the **»** overflow button: hold **⌘** and drag the icon closer to the clock.
2. **Paste links** into the box - one, or a whole batch, one per line. A playlist link
   (`youtube.com/playlist?list=…`) downloads the whole playlist into a folder of its own, numbered
   in playlist order: `01 - Song.mp3`, `02 - …`.
3. Choose **MP3 (audio only)** or **Video (mp4)**, and how many links download **At once**.
   The **sliders button** next to it holds three options, all on by default:
   - **Tidy titles and tags**: `(Official Music Video)`, `[HD]`, `(Lyrics)`, `(Clip officiel)` and
     trailing `#hashtags` are cut from the name, and `Artist - Song` fills the artist and title tags
     a car stereo shows. Brackets without such words, like `(Live 1982)`, stay.
   - **Same loudness (MP3)**: every track is brought to -14 LUFS, like streaming services do, so
     the volume knob stays put from one song to the next.
   - **Skip what's already on the drive**: a video that is anywhere on the target USB drive, in the
     same format, is not downloaded again; the row says "already on the drive".
4. Click **Save To** and pick a USB drive, a recent folder or **Choose Folder…**.
5. Click **Download** (or press ⌘Return). Each link shows its progress; the magnifier on a finished
   one shows the file in Finder. You can paste more links while it works - they join the queue.
   **Pause** freezes every download and **Resume** continues where it stopped; **⊗** cancels one link,
   **Stop** cancels all of them. **↻** on a failed link downloads it again, and once the queue is
   done, **Retry** re-queues every failed link at once.
6. Saving to a USB drive? When the downloads are finished, open **Save To** → **Clean "DRIVE"…**
   and click **Clean and Eject**. A playlist that failed halfway? **↻** downloads only the videos
   that are not on the drive yet.

The first time you save to a USB drive, macOS asks whether YTGrab may access removable volumes:
click **Allow**.

### Cleaning a USB drive

macOS writes hidden files to every USB drive it touches: a `._name` twin for each file, `.DS_Store`
in every folder and a `.fseventsd` folder. Macs hide them, but car stereos, TVs and Windows show
`._song.mp3` as a broken or empty track. **Save To** → **Clean "DRIVE"…** first shows how many
tracks the drive has and how much junk; **Clean** then removes, on the whole drive:

- all `._*` files, in every folder;
- all `.DS_Store` files;
- the `.fseventsd` folder.

It leaves alone `.metadata_never_index` (it keeps Spotlight from indexing the drive),
`System Volume Information` (Windows), and `.Spotlight-V100` and `.Trashes`. Afterwards it counts
the tracks again (audio and video files) and walks the whole drive once more: if a `._` file is
still there, you see its full path and the error deleting it gave, nothing fails silently. It also
shows how much space was freed. **Clean and Eject** ejects the drive as well, so macOS has no chance
to write new junk before you unplug it. Only USB drives and external disks are offered: never the
Mac's own disk, Recovery or a mounted disk image.

**Sort folders A-Z** (on by default) also fixes the order. Many car stereos play files in the order
they were written to the stick, not by name, so a song downloaded later plays last. YTGrab moves
every folder's entries into a temporary folder and back in A-Z order (Finder's order: `2` before
`10`), which rewrites them in that order. A move on the same drive only rewrites the folder entry,
the music itself is not copied, and folders that are already in order are left alone.

## Features

- **Batches.** Paste any text with links: one per line, space separated, even glued together.
  The same video written two ways (`youtu.be/…`, `watch?v=…&list=…`, `shorts/…`) is downloaded once.
- **MP3** in the best quality (VBR ~245 kbps) with title, artist and the video thumbnail as cover art,
  the same loudness for every track, and names without `(Official Video)` and the like.
- **Playlists** into a folder of their own, numbered `01 -`, `02 -` (or `001 -` from 100 videos), with
  the playlist as the album and its order as track numbers.
- **Skips what is already on the drive**, found by the video link YTGrab writes into every file's tags,
  so renamed and moved files count too.
- **Video** as MP4 in H.264 and AAC, so it plays on TVs, car stereos and in QuickTime.
- **USB friendly.** Characters FAT and exFAT reject are removed from file names, the `._name` files
  macOS leaves on such drives are deleted, and parts are downloaded on the Mac first, so an
  interrupted download leaves no half-written files on the stick.
- **Private videos.** If YouTube asks to sign in, YTGrab retries with your Chrome session
  (macOS asks once for access to "Chrome Safe Storage" in the keychain).
- **Parallel downloads**, 1 to 10 at once (3 by default), with a queue for the rest.
- **Pause and resume** the whole batch, cancel a single link or stop everything.
- **Retry** a failed link with one click, or all failed links at once.
- **USB drive cleaning** with a track count check, **A-Z sorting** for car stereos, and eject in the
  same click.
- Remembers the folder and the mode, lists plugged-in drives and recent folders, and warns
  when the chosen USB drive is not plugged in.
- English and Russian interface, following the system language.
- **Launch at login** checkbox.

## Dependencies

| Tool | What for | |
|---|---|---|
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | downloads from YouTube | required |
| [ffmpeg](https://ffmpeg.org) | converts to MP3, merges video and audio, embeds cover art | required |
| [Deno](https://deno.com) | lets yt-dlp solve YouTube's JavaScript challenges; without it some formats may be missing | recommended, `brew install yt-dlp` brings it |
| Google Chrome | only for private videos: YTGrab borrows your YouTube sign-in from it | optional |

YTGrab looks for the tools in `/opt/homebrew/bin`, `/usr/local/bin` and `~/.local/bin`.
The app itself is Swift and SwiftUI with no third-party packages.

YouTube changes often and yt-dlp follows quickly. If downloads start failing, update it first:
`brew upgrade yt-dlp`.

## Command line

The engine is a bash script inside the app, and it works on its own too:

```bash
ln -s /Applications/YTGrab.app/Contents/Resources/ytgrab /usr/local/bin/ytgrab   # optional, once

ytgrab mp3 -d "/Volumes/USB/Music" LINK1 LINK2 ...
ytgrab video -f links.txt          # links from a text file, saved to ~/Downloads
ytgrab mp3 -d /Volumes/USB "https://www.youtube.com/playlist?list=…"   # a whole playlist
ytgrab mp3 --keep-titles --no-normalize --no-skip -d ~/Music LINK      # options off
ytgrab clean --scan                # count tracks and junk on the plugged-in USB drive
ytgrab clean --sort --eject /Volumes/USB  # remove macOS junk, sort folders A-Z, eject
```

From the command line the links of one call download one after another; the app runs several calls at once.

Everything is logged to `~/Library/Logs/ytgrab.log` (the **Log** button opens it).

## Build from source

Only the Command Line Tools are required (`xcode-select --install`), full Xcode is optional.

```bash
git clone https://github.com/orhan17/YTGrab.git
cd YTGrab
./build.sh --install   # build, copy to /Applications and launch
```

Other commands:

```bash
./build.sh                    # build build/YTGrab.app
./build.sh --release          # universal build packed into build/YTGrab.zip and .dmg for a release
./test.sh                     # tests for link parsing and output parsing
./scripts/snapshot.sh         # render docs/panel.png
swift scripts/make-icon.swift # redraw Resources/AppIcon.icns and docs/icon.png
```

## How it works

| File | Role |
|---|---|
| `Resources/ytgrab` | The download engine: finds the links, runs yt-dlp for each one, retries private videos with Chrome cookies, prints `File:` and `ERROR:` lines; `ytgrab clean` hands over to the app's binary |
| `Sources/YTGrabCore/Links.swift` | Finds YouTube links in any text and reduces each video to one canonical link |
| `Sources/YTGrabCore/Output.swift` | Turns the script's output into progress, titles, file names and errors; splits the byte stream into lines |
| `Sources/YTGrabCore/DriveCleaner.swift` | Counts tracks and junk on a drive, deletes the junk, checks the result |
| `Sources/YTGrabCore/DriveSorter.swift` | Rewrites every folder's entries in A-Z order |
| `Sources/YTGrabCore/DriveIndex.swift` | Reads the video link from MP3 (ID3) and MP4 tags to find what is already on a drive |
| `Sources/YTGrab/Drives.swift` | Tells USB drives from the Mac's own disks and disk images, ejects them |
| `Sources/YTGrab/CleanCommand.swift` | `ytgrab clean`, the drive index and the tidy-up after downloads, run by the app's binary |
| `Sources/YTGrab/Model.swift` | The queue: runs one script per link, several at once, pauses and stops process trees, scans and cleans drives, keeps settings |
| `Sources/YTGrab/PanelView.swift` | The SwiftUI panel that opens from the menu bar |
| `Sources/YTGrab/YTGrabApp.swift` | The `MenuBarExtra` app, its icon with a `2/5` counter, and the demo window for screenshots |

Design decisions and pitfalls:

- **The script is the source of truth.** The app only starts it and reads its output, so the same
  downloads work from Terminal, and a yt-dlp change usually means editing one bash file.
- **Bytes, not text.** yt-dlp redraws progress with `\r` and ends other lines with `\n`. Output is
  buffered as bytes and cut on both, so a Cyrillic letter split between two reads is not garbled.
- **Wait for the end of output, not for the exit.** `terminationHandler` can fire before the last
  lines are read, and the last line carries the file name.
- **Pause and Stop reach the whole process tree.** The script runs yt-dlp, which runs ffmpeg;
  signalling only the script would leave yt-dlp downloading in the background. Pause is `SIGSTOP`
  to every process and Resume is `SIGCONT`; if the connection dropped meanwhile, yt-dlp resumes the
  download from where it was. Stop sends `SIGTERM` and then `SIGCONT`, because a paused process
  acts on `SIGTERM` only once it runs again.
- **One temp folder per run.** Parallel runs would otherwise share part files when two videos
  have the same title.
- **Cleaning walks the drive with `readdir`, not FileManager.** On FAT and exFAT drives the kernel
  hides `._` files from the call FileManager lists folders with, so it finds none of them.
- **Names with accents on exFAT.** macOS lists them decomposed (NFD: `e` + a combining accent).
  `stat` with that name works, but on macOS 27's exFAT driver `unlink` with the very same name fails
  with "No such file or directory", while the precomposed name (NFC) works. So every file is first
  deleted by the exact name `readdir` returned, and only if that fails this way, by the other
  form - after checking that both names lead to the same file. `rm -f` hid this error, and the
  first version left exactly the `._` files of songs like "Millénaire" or "Sinéad O'Connor".
- **Disk images are told apart by their model.** DiskArbitration gives a mounted .dmg no "internal"
  flag at all; its model is "Disk Image".
- **Read one tag, not the first link.** yt-dlp also embeds the video's description, which often
  links to other videos. The index reads only the `purl`/`comment` field (ID3 TXXX or COMM, MP4
  `©cmt`) and walks the ID3 frames one by one, so the cover picture is never loaded.
- **`loudnorm` needs `-ar`.** ffmpeg's loudness filter works at 192 kHz inside and outputs that unless
  the sample rate is set; YTGrab asks for 44.1 kHz.
- **A copied folder descriptor shares its read position.** `fdopendir(dup(fd))` reads on from where
  the previous listing of the same folder stopped, so the second listing comes back empty without
  `rewinddir`.
- **H.264, not the best codec.** YouTube's best streams are VP9 or AV1, which many TVs and car
  stereos can't play. H.264 tops out at 1080p but plays everywhere.
- **An English `.lproj` is required.** With `ru.lproj` as the only localization, macOS would show
  Russian to everyone, even though the keys are English.
- **The signature is pinned to the bundle id.** An ad-hoc signature's requirement is its hash, so
  every update would lose the removable-volume permission without it.

## Limitations

- YouTube only, even though yt-dlp supports many more sites
- many parallel downloads from one address can make YouTube ask "confirm you're not a bot";
  YTGrab then retries with your Chrome sign-in, or lower **At once**
- video is limited to 1080p (H.264)
- the same loudness is for MP3 only, and it is a single pass: long talks with quiet and loud parts
  may end up a little under -14 LUFS
- only `playlist?list=…` links download a playlist; a video opened from a playlist
  (`watch?v=…&list=…`) downloads just that video
- files over 4 GB don't fit on a FAT32 drive; use exFAT for long videos
- private videos need Google Chrome with you signed in to YouTube
- the app is ad-hoc signed and not notarized by Apple, so a copy downloaded in a browser needs
  **Open Anyway** once; the Terminal install and building it yourself avoid that

## Contributing

Bug reports, translations and pull requests are welcome - see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT, see [LICENSE](LICENSE).
