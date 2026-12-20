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

<img src="docs/cover-en.png" width="100%" alt="Four friends in a large activity widget, small activity and server widgets, and a voice channel with five participants">

<sub>Sample data rendered with the same SwiftUI views used by the widgets.</sub>

</div>

## Widgets

| Size | Activity | Servers |
| --- | --- | --- |
| Small | One person’s game, elapsed time, and Spotify track | One banner or online counts for two servers |
| Medium | Game details, album art, artist, and playback progress | Voice channel and participants |
| Large | Up to four favorites in one list | Up to five visible members, with a name filter |

- A game and a Spotify track can appear together. Artwork, details, and elapsed time depend on what’s shared.
- With the bot connected, search all members in Servers, including offline users. Bots appear separately. The large roster widget shows the first five matches.
- Favorites also support streaming, watching, listening, competing and custom statuses.
- Tap a medium server widget to open the channel in Discord. You decide whether to join.
- The app follows your iPhone’s light or dark appearance. Choose English or Japanese for each widget.

**Inbox is a mockup.** It uses sample messages and cannot read DMs, fetch unread counts, or mark messages as read.

## Inside the app

<p align="center">
  <a href="docs/screens/home-en.png"><img src="docs/screens/home-en.png" width="23%" alt="Home"></a>
  <a href="docs/screens/servers-en.png"><img src="docs/screens/servers-en.png" width="23%" alt="Servers"></a>
  <a href="docs/screens/widgets-en.png"><img src="docs/screens/widgets-en.png" width="23%" alt="Widgets"></a>
  <a href="docs/screens/settings-en.png"><img src="docs/screens/settings-en.png" width="23%" alt="Settings"></a>
</p>

Captured with sample data on the iPhone 17 Pro simulator running iOS 26.2 in Build 2. Build 6 shows setup instructions on first launch. Select an image to view it at full size. [View Home in light mode](docs/screens/light-en.png)

<a id="download"></a>

## Download and install

CordPeek requires an **iPhone running iOS 17 or later**. The development build is an unsigned IPA that you sign yourself.

**[v0.4.0 · Build 6](https://github.com/Crazy-ontyan/CordPeek/actions/runs/50619941217)** · [SHA-256](docs/build-6.sha256) · [Corresponding source](https://github.com/Crazy-ontyan/CordPeek/tree/bcff3d0b5bcfc2e23f7443e9ee119552602af84b)

1. Sign in to GitHub and download **CordPeek** under **Artifacts** on the workflow run. If it has expired, choose a recent successful [Build IPA run](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) or [build from source](#build).
2. Extract the ZIP and save `CordPeek.ipa` to Files on your iPhone. The checksum above applies only to the **extracted Build 6 IPA**.
3. In [SideStore](https://sidestore.io/), open **My Apps → +** and choose the IPA. **Keep the app extensions** when prompted. Removing them removes the widgets.

Build 6 passed the GitHub Actions build and package checks, including verification of the WidgetKit extension. It has not been tested on a physical iPhone.

<a id="setup"></a>

## Set up

### With your own bot

Follow the [bot setup guide](Bot/README.md#en) to connect Discord and Tailscale. Neither Lanyard nor the public Discord widget is required.

1. Enter the bot’s HTTPS address in **Home → Connect Bot**.
2. Choose **Test Connection → Import and Save** to connect the server. Skip this if the bot is already connected.
3. Open **Servers → Members** and tap **☆** beside a name to see their activity on **Home**. Tap **★** to remove them. No user ID entry or bot restart is needed.
4. In **Widgets**, select the layout and tap **Copy Source and IDs**. Long press the Home Screen widget and paste the entire value in the ID field under **Edit Widget**. With five or more favorites, choose a group of up to four for each large widget.

Favorites are stored on each iPhone. To change the people in an existing widget, copy and paste its settings again.

### With public APIs

Turn on [Developer Mode in Discord](https://support.discord.com/hc/en-us/articles/206346498) to copy user and server IDs.

#### Games and Spotify

By default, CordPeek uses [Lanyard](https://github.com/Phineas/lanyard). Each person must already share their presence through that service. To use your own endpoint, read the [custom API guide](docs/custom-api.md#english) first.

1. In **Home → +**, enter up to four Discord user IDs, separated by commas or new lines.
2. Open **Widgets → Activity**, select a size, and tap **Copy ID or Link**.
3. Add CordPeek to your iPhone Home Screen. Press and hold the widget, select **Edit Widget**, and paste the IDs.

#### Servers and voice channels

In **Servers → +**, enter a server ID or channel link. Choose a layout in **Widgets → Servers** and paste the ID into the Home Screen widget as above. For two servers, choose the small widget and enable **Two servers**.

Counts require Discord’s [public server widget](https://docs.discord.com/developers/resources/guild#guild-widget-object). Enabling it makes information visible outside the server. Use **Shortcut only** if you want to keep the widget disabled on Discord.

<a id="privacy"></a>

## Privacy and refresh behavior

> [!IMPORTANT]
> The app and each Home Screen widget store settings separately. When using the bot, choose **Copy Source and IDs**. Without an endpoint, user IDs go to Lanyard and server IDs go to Discord.

| Action | Data and destination |
| --- | --- |
| Refresh activity | User IDs go to Lanyard or the HTTPS endpoint you configure. |
| Refresh server data | Server IDs go to Discord’s public API or your configured bot. |
| Display artwork | Images load from Discord’s media services and Spotify’s image servers. |

CordPeek saves configured IDs, your custom endpoint, and display preferences on the device. It doesn’t ask for your Discord password, user token, or bot token. Anyone who knows a user’s ID can query the information that person shares through Lanyard.

[iOS schedules widget refreshes](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date). A moving timer can outlast a game session, and a track change may take time to appear. Bot widgets request a refresh after five minutes. Use the refresh button to request an earlier update.

With the bot connected, the app listens for changes to the visible tab and refetches data when Discord sends an update. Listening stops when the app goes into the background. The public defaults use 30 seconds for activity and 60 seconds for servers. Pull down on Home or Servers to refresh manually.

The bot shows current activity shared with the server. Recent history and information shared only with friends may differ. Check the [Discord sharing settings](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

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
