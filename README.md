# iList

<p align="center">
  <img src="https://github.com/hecan3d/iList/screenshot_dark.PNG" width="280" alt="Dark Theme" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="https://github.com/hecan3d/iList/screenshot_light.PNG" width="280" alt="Light Theme" />
</p>

A lightweight native YouTube Music client for iOS 12 (built and tested on iPhone 6 Plus, iOS 12.5.8).
Written from scratch in Objective-C with UIKit and AVFoundation — no Compose, no SwiftUI, no third-party dependencies.

> Unofficial client, not affiliated with or endorsed by YouTube or Google. For personal use; using it may violate YouTube's Terms of Service.

![platform](https://img.shields.io/badge/platform-iOS%2012.0%2B%20arm64-lightgrey) ![language](https://img.shields.io/badge/language-Objective--C-blue)

## Features

- **Home** — mood chips and shelves from YouTube Music, personalized when signed in
- **Search** — live suggestions, search history, filters (songs / playlists / albums / artists), artist pages
- **Account** — Google sign-in via `WKWebView` (SAPISIDHASH session, no SDK), liked songs sync
- **Playlists** — 10 sort modes, in-playlist search, play all / shuffle, create, rename, delete, add/remove tracks
- **Player** — background playback and lock-screen controls (Now Playing), tap/drag seek, shuffle, repeat (off / all / one), sleep timer, queue with play-next / add / remove, like ❤️, radio by track
- **Radio** — 50-track `RDAMVM…` mix for any song
- **Offline cache** — tracks are fetched with byte-range requests and cached locally; per-track cache screen (delete one / clear all)
- **Lyrics** — plain and synced LRC lyrics from lrclib, with current-line highlighting
- **Stats & history** — top tracks / artists, total listening time, plays by day and hour, recently played
- **Localization** — Russian and English; follows the system language by default, switchable in Settings
- **Appearance** — light and dark themes, 6 accent colors
- **Scrobbling** — ListenBrainz (token) and Last.fm (web sign-in)
- **Persistent state** — queue, current track, position, shuffle/repeat and playlist sort settings survive restarts
- **iOS 12 UI** — classic Music-app look with Ionicons-style glyphs

## How it works

- **Audio**: InnerTube `player` with the `VISIONOS` client + anonymous `visitorData` returns direct AAC (itag 140, m4a) URLs. `Range: bytes=0-` requests work around googlevideo throttling (~32 KB/s without it). Tracks are downloaded to a local cache and played by `AVPlayer`. The fragmented-MP4 header is patched in place (durations in `mvhd`/`tkhd`/`mdhd` are zeroed) because AVFoundation on iOS 12 otherwise reports 2× duration with a silent second half.
- **Auth**: sign-in happens in `WKWebView`; the `SAPISID` cookie is used to build `SAPISIDHASH` headers. All InnerTube requests use an ephemeral `NSURLSession` with no cookie jar, so the anonymous player visitor is never mixed with the signed-in one.
- **Build**: [Theos](https://theos.dev) + iPhoneOS 12.4 SDK. Do **not** build against the 16.5 SDK: it links `AVFAudio`, which does not exist on iOS 12.

## Build

Requirements: Theos, iPhoneOS 12.4 SDK, `ldid`, `dpkg-deb`, arm64 toolchain (Linux, macOS or WSL).

```sh
export THEOS=/path/to/theos
make package
```

Output: `packages/com.tim.ilist_*.deb`. Install on a jailbroken device (`/Applications/iList.app`):

```sh
dpkg -i com.tim.ilist_*.deb
uicache -p /Applications/iList.app
```

## Layout

- `InnerTube.*` — API client (search, browse, playlists, likes, radio, artist pages, lyrics, playlist mutations)
- `Player.*` — `AVPlayer` wrapper: queue, cache, background audio, Now Playing, stats/scrobbling hooks
- `Stats.*` — local listening statistics and search history
- `Scrobble.*` — ListenBrainz / Last.fm scrobbling
- `Localization.*` + `Resources/en_strings.plist` — Russian/English UI strings
- `*ViewController.*`, `Cells.*`, `HomeCells.*`, `TrackMenu.*`, `Theme.*`, `Artwork.*` — UI
- `Resources/` — `Info.plist`, icons, launch images

## License

GPL-3.0. Not affiliated with YouTube or Google.
