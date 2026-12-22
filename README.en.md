<div align="center">

<img src="App/Brand.xcassets/PeekMark.imageset/PeekMark.svg" width="96" height="96" alt="CordPeek">

# CordPeek

**See what friends are playing, what they’re listening to, and who’s in voice chat.**<br>
An unofficial iPhone widget for public Discord activity and server information.

[![Build IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml/badge.svg?branch=main)](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml)
[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-25262E?logo=apple&logoColor=white)](project.yml)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white)](App)
[![WidgetKit](https://img.shields.io/badge/WidgetKit-5554DC)](Widget)
[![GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-00694F)](LICENSE)

**[Download](#download) · [Set up](#setup) · [Privacy](#privacy) · [Build](#build) · [日本語](README.md)**

<img src="docs/cover-en.png" width="100%" alt="Four friends in a large activity widget, a game and music, a server without a banner and a three-member server list">

<sub>SwiftUI previews from Build 22. Only Sora has a sample profile banner.</sub>

</div>

## Widgets

| Widget | Sizes | What it shows |
| --- | --- | --- |
| Activity | Small, medium | A favorite’s game, elapsed time, current track and cover. Pin a person or rotate through favorites. |
| Activity | Large | Up to four favorites by name. Each row shows two items at most, prioritizing games, music, then statuses. |
| Activity | Lock Screen | Rectangular, inline and circular views of a favorite. |
| Servers | Small, medium, large | A banner and online count, a pair of servers, or a member list. |
| Voice | Small, medium, large | Members in voice and their channels. |
| Inbox | Large | Recent channel posts with individual and bulk read actions. |

Online members, including idle and busy, appear first. Favorites lead each group. Long names and tracks end in an ellipsis. Medium and large server widgets prefer a game, then music, then online status. They omit custom statuses.

Avatar decorations, nameplates and profile banners appear as still images. Server profiles take priority. Missing banners leave a solid background. The bot caches global banner results for five minutes.

<img src="docs/channels-en.png" width="100%" alt="Inbox, Voice and Activity widgets with fictional members and posts.">

<sub>Inbox, Voice and Activity widgets with fictional members and posts.</sub>

## Inside the app

<p align="center">
  <a href="docs/screens/home-en.png"><img src="docs/screens/home-en.png" width="23%" alt="Home"></a>
  <a href="docs/screens/servers-en.png"><img src="docs/screens/servers-en.png" width="23%" alt="Servers"></a>
  <a href="docs/screens/widgets-en.png"><img src="docs/screens/widgets-en.png" width="23%" alt="Widgets"></a>
  <a href="docs/screens/settings-en.png"><img src="docs/screens/settings-en.png" width="23%" alt="Settings"></a>
</p>

Captured with Build 22 sample data on the iPhone 17 Pro simulator running iOS 26.2. Select an image to view it at full size. See [Home](docs/screens/light-en.png) and [Servers](docs/screens/servers-light-en.png) in light mode.

<a id="download"></a>

## Download and install

CordPeek requires an **iPhone running iOS 17 or later**. The IPA is ad hoc signed to preserve App Group entitlements. Sign it again with your Apple account during installation.

**[v0.10.0 · Build 24](https://github.com/Crazy-ontyan/CordPeek/actions/runs/51079950744)** · [SHA-256](docs/build-24.sha256) · [Corresponding source](https://github.com/Crazy-ontyan/CordPeek/tree/a9fd03a9084597e0d1ca8dc94e4aff3a5cb27817)

1. Sign in to GitHub and download **CordPeek** under **Artifacts** on the workflow run. If it has expired, choose a recent successful [Build IPA run](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) or [build from source](#build).
2. Extract the ZIP and save `CordPeek.ipa` to Files on your iPhone. The checksum above applies only to the **extracted Build 24 IPA**.
3. In [SideStore](https://sidestore.io/), open **My Apps → +** and choose the IPA. **Keep the app extensions** when prompted. Removing them removes the widgets.

Build 24 passed the GitHub Actions build and package checks, including verification of the WidgetKit extension. It has not been tested on a physical iPhone.

<a id="setup"></a>

## Set up

| Goal | Where to start | What to enter |
| --- | --- | --- |
| Server members, voice and channel posts | Settings → Add Server | Registration URL from the operator or the bot’s HTTPS URL |
| Public server counts and voice | Settings → Add Server | Discord channel link for a server with the public widget enabled |
| Public activity via Lanyard | Settings → Manage Lanyard user IDs | Discord IDs published through [Lanyard](https://github.com/Phineas/lanyard) |

Register each server separately. Each bot-backed server needs its own HTTPS endpoint. Use **Manage Servers** to rename, filter, reorder or remove entries. Treat invitation links like passwords and accept them only from trusted operators. Never enter a Discord token in CordPeek. Operators can follow the [bot setup guide](Bot/README.md).

Choose a server in Servers and tap the star beside a member. Switch the source on Home to view favorites from another server or Lanyard. The public server widget uses anonymous IDs and does not support favorites.

Changing **Default server** in Widgets also changes the Servers tab and any Servers or Voice widgets without a pinned server. Choose the Home activity source separately.

### Customize each widget

1. Touch and hold the Home Screen and choose **CordPeek** in the widget gallery. For Lock Screen widgets, choose Activity in the Lock Screen editor.
2. Open **Edit Widget** and choose a server or activity source to pin it independently of the app.
3. Choose a person or enable Shuffle Favorites on small and medium widgets. Large widgets support up to four people with Choose Individually. Voice can be limited to a channel ID.
4. Choose one of six backgrounds. Depending on the widget, hide banners, artwork, nameplates, progress bars, timers or the age of the last update.

Use **Settings → Hidden apps** to filter apps by their Discord names, separated by commas or new lines. Tap a track to open Spotify, Apple Music or YouTube Music. CordPeek links directly to a Spotify track when an ID is available. Otherwise it searches by title and artist. Set your preferred service separately in the app and widgets.

### Inbox

Open **Settings → Inbox**, choose a bot server and select channels. To filter for direct user mentions, enable **Only mentions of me** and choose your account.

- The operator must enable Inbox. CordPeek checks the latest 30 posts per selected channel. Only regular channels readable by the bot and everyone, including history, are eligible.
- The large widget shows the three newest unread posts. Hide message previews in Edit Widget. Tap a post to open it in Discord.
- Read status belongs to CordPeek on this device. CordPeek does not read DMs or change Discord read receipts.

<a id="privacy"></a>

## Privacy and refresh behavior

CordPeek sends server, user and selected channel IDs to the source you choose. Inbox uses post text for display and stores post IDs for read status. Consider who can see your widgets and Lock Screen. Invitation codes are redeemed once. The shared keychain stores access credentials. Artwork loads from Discord and music providers. Opening a song shares its track ID or search terms with the selected service.

Only activity shared with the selected service is visible. Friends-only activity may be unavailable. Check [Discord’s sharing settings](https://support.discord.com/hc/en-us/articles/7931156448919).

- Widget refresh buttons and the **Refresh CordPeek Widgets** shortcut request updates for Activity, Servers, Voice and Inbox together. The shortcut also works in an automation triggered by closing selected apps.
- CordPeek requests a refresh about three seconds after a known track end. Favorites rotate in roughly five-minute slots. [iOS controls actual widget refresh times](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date).
- While open, the app listens for bot changes. Inbox refreshes roughly once a minute while visible and supports pull to refresh.

<a id="build"></a>

## Build from source

On macOS, select Xcode 26 or later and install [XcodeGen](https://github.com/yonaskolb/XcodeGen) with [Homebrew](https://brew.sh/).

```sh
git clone https://github.com/Crazy-ontyan/CordPeek.git
cd CordPeek
brew install xcodegen
bash build.sh
```

The [build script](build.sh) runs tests, builds the Release target, [checks the package](Tests/check_ipa.py), and writes `build/CordPeek.ipa`. Without a Mac, enable Actions in your fork and select **Actions → Build IPA → Run workflow**.

## Contributing

When [reporting a bug](https://github.com/Crazy-ontyan/CordPeek/issues), include your iOS version, build number, widget size, and steps to reproduce it. Redact user IDs, private channel names, and API URLs from screenshots. In pull requests, describe the change and how you tested it.

## License

CordPeek is licensed under the **[GNU General Public License v3.0 only](LICENSE)** (`GPL-3.0-only`). See [third-party notices](THIRD_PARTY_NOTICES.md) for credits and separate terms.

CordPeek is an independent project. It is not affiliated with or endorsed by Discord, Spotify, or Apple.
