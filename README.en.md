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

<sub>SwiftUI previews from Build 12. Long names end in an ellipsis to keep online status visible.</sub>

</div>

## Widgets

| Size | Activity | Servers |
| --- | --- | --- |
| Small | One person’s game, elapsed time, and current track | One banner or online counts for two servers |
| Medium | Game details, album art, artist, and playback progress | Up to three members with names and a game, track, or online status |
| Large | Up to four favorites in one list | The same details for up to five members, with a name filter |

- Home shows all current activities. Activity widgets show up to two per person, prioritizing games, music, then statuses. Artwork, details, and elapsed time depend on what’s shared.
- Home and Activity widgets show track titles and artists shared on Discord by Spotify, Apple Music, YouTube Music, and other players. Cover art appears when available, and a progress bar appears when the player shares both start and end times. CordPeek supports all players that share tracks as Listening and selected players that share them as Playing.
- With the bot connected, medium and large Servers widgets show one detail per member in order of priority — game, music, then online status. For music, the widget shows the track title or, if missing, the artist. Long titles end in an ellipsis. Custom statuses stay hidden.
- With the bot connected, search all members in Servers, including offline users. Bots appear separately. Long names end in an ellipsis to leave room for status and activity.
- The bot supplies server icons and banners. The Servers tab and widgets show static banners. Missing banners use a solid color. Missing icons use initials.
- The app and widgets show Discord avatar decorations as still images. When connected to the bot, server-specific decorations take priority. If a decoration is missing or unavailable, the avatar appears on its own.
- Static profile banners appear above each Home activity card’s details, behind the name in small and medium Activity widgets, and behind each member’s row in large widgets. Server-specific banners take priority. Missing images leave a solid background. The bot caches global banner results for five minutes, so changes appear on the next refresh after that cache expires.
- Favorites also support streaming, watching, listening, competing and custom statuses.
- Online members (including idle and busy) appear first. Favorites lead each group. Small server widgets show online avatars.
- Choose **System**, **Light**, or **Dark** in **Settings → Theme**. The app remembers your choice across launches. Widgets keep their dark appearance and can each use English or Japanese.

**Inbox is a mockup.** It uses sample messages and cannot read DMs, fetch unread counts, or mark messages as read.

## Inside the app

<p align="center">
  <a href="docs/screens/home-en.png"><img src="docs/screens/home-en.png" width="23%" alt="Home"></a>
  <a href="docs/screens/servers-en.png"><img src="docs/screens/servers-en.png" width="23%" alt="Servers"></a>
  <a href="docs/screens/widgets-en.png"><img src="docs/screens/widgets-en.png" width="23%" alt="Widgets"></a>
  <a href="docs/screens/settings-en.png"><img src="docs/screens/settings-en.png" width="23%" alt="Settings"></a>
</p>

Captured with Build 12 sample data on the iPhone 17 Pro simulator running iOS 26.2. Select an image to view it at full size. See [Home](docs/screens/light-en.png) and [Servers](docs/screens/servers-light-en.png) in light mode.

<a id="download"></a>

## Download and install

CordPeek requires an **iPhone running iOS 17 or later**. The IPA is ad hoc signed to preserve App Group entitlements. Sign it again with your Apple account during installation.

**[v0.8.6 · Build 19](https://github.com/Crazy-ontyan/CordPeek/actions/runs/51066447406)** · [SHA-256](docs/build-19.sha256) · [Corresponding source](https://github.com/Crazy-ontyan/CordPeek/tree/fd072a2056fb925fdff0e23e5743a7f169c48b8c)

1. Sign in to GitHub and download **CordPeek** under **Artifacts** on the workflow run. If it has expired, choose a recent successful [Build IPA run](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) or [build from source](#build).
2. Extract the ZIP and save `CordPeek.ipa` to Files on your iPhone. The checksum above applies only to the **extracted Build 19 IPA**.
3. In [SideStore](https://sidestore.io/), open **My Apps → +** and choose the IPA. **Keep the app extensions** when prompted. Removing them removes the widgets.

Build 19 passed the GitHub Actions build and package checks, including verification of the WidgetKit extension. It has not been tested on a physical iPhone.

<a id="setup"></a>

## Set up

### With your own bot

Follow the [bot setup guide](Bot/README.md#en) to connect Discord and Tailscale. Neither Lanyard nor the public Discord widget is required.

1. Enter the bot’s HTTPS address in **Home → Connect Bot**.
2. Choose **Test Connection → Import and Save** to connect the server. Skip this if the bot is already connected.
3. Open **Servers → Members** and tap **☆** beside a name to see their activity on **Home**. Tap **★** to remove them. No user ID entry or bot restart is needed.
4. Open CordPeek once after updating. Check for **Linked to the app** in **Widgets**, then add the widget to your Home Screen. Favorites and sources sync automatically.

#### Optional Cloudflare connection

After [setting up the Worker](Worker/README.md), connect Tailscale on your iPhone for initial pairing. Open **Settings → Connect Bot**, keep the existing `.ts.net` URL, and enable **Prefer Cloudflare**. Tap **Test Connection → Import and Save**. Your favorites for the same server stay in place. Disconnect Tailscale and pull down on Home to verify the new route.

The app and widget share a device-only Keychain item. Cloudflare terminates HTTPS and handles requests containing member and activity data. Network failures, HTTP 429 and server errors retry through Tailscale when it is connected. To return to Tailscale only, connect it, turn off the switch, test and save again.

### Customize each widget

Long press a widget and choose **Edit Widget**.

- For **small and medium Activity**, enable **Sync with App**, turn off **Shuffle favorites**, and choose a name under **Favorite member**. The widget follows the same person even if the list order changes. If you remove that favorite, return here to choose someone else.
- Enable **Shuffle favorites** to request a change roughly every five minutes. When the bot supplies status, online members appear first in each cycle. A single favorite stays visible.
- For **large Activity**, enable **Sync with App** and **Choose individually**, then pick names in **Member 1** through **Member 4**. Each widget can have its own selection. Empty slots, duplicates, and people removed from favorites are skipped. Online members appear first among those selected.
- To use groups again, turn off **Choose individually**. Set **Position** to 1 for the first four favorites, 2 for the next four, and so on.
- **Servers** defaults to the first server. Enable **Show Second Server** to switch, or **Two Servers** for both on the small widget.
- To pin settings manually, turn off **Sync with App** and copy the value from **Pin manually** in CordPeek.

### Refresh when you leave an app (iOS 27)

1. In Shortcuts, create a shortcut and add **Refresh CordPeek Widgets**.
2. In the editor, choose **Automation → App** and select the apps you want, such as Discord.
3. Select only **Is Closed**, disable notifications and confirmation before running, then save.

[Closing or switching away from a selected app](https://support.apple.com/guide/shortcuts/apde31e9638b/ios) requests an update for Activity and Servers without opening CordPeek. No push notifications or additional bot configuration are required. iOS decides when the widgets refresh.

### With public APIs

Turn on [Developer Mode in Discord](https://support.discord.com/hc/en-us/articles/206346498) to copy user and server IDs.

#### Games and music

By default, CordPeek uses [Lanyard](https://github.com/Phineas/lanyard). Each person must already share their presence through that service. To use your own endpoint, read the [custom API guide](docs/custom-api.md#english) first.

1. In **Home → +**, enter up to four Discord user IDs, separated by commas or new lines.
2. Add Activity to your Home Screen. Linked widgets use your app settings.

#### Servers and members

In **Servers → +**, enter a server ID or channel link and add Servers to the Home Screen. The public API anonymizes member IDs, so favorites cannot be matched.

Counts require Discord’s [public server widget](https://docs.discord.com/developers/resources/guild#guild-widget-object). Enabling it makes information visible outside the server. Use **Shortcut only** if you want to keep the widget disabled on Discord.

<a id="privacy"></a>

## Privacy and refresh behavior

> [!IMPORTANT]
> Automatic sync requires a shared App Group. If the app shows **Check sharing**, verify the signing entitlements. Without a manual endpoint, standalone widgets send user IDs to Lanyard and server IDs to Discord.

| Action | Data and destination |
| --- | --- |
| Refresh activity | User IDs go to Lanyard or the HTTPS endpoint you configure. |
| Refresh server data | Server IDs go to Discord’s public API or your configured bot. |
| Check music in the server list | Your configured bot receives IDs of visible online members without a game, up to three in medium and five in large. |
| Display artwork | Images load from Discord’s media services and Spotify’s image servers. |

CordPeek stores IDs, favorites’ display names and usernames, your custom endpoint, and display preferences on the device. The widget picker uses names already loaded by the app. CordPeek doesn’t ask for your Discord password, user token, or bot token. Anyone who knows a user’s ID can query the information that person shares through Lanyard.

When the player shares a track’s end time, CordPeek requests a refresh about three seconds after it ends. This applies to all Activity widgets, including Shuffle Favorites, and to medium and large Servers widgets. Lists use the earliest track ending. An earlier regular refresh still takes priority, typically about five minutes after a bot fetch.

[iOS schedules widget updates](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date), so the next track may appear later. While waiting for fresh data, a single-person widget with no other activity labels the previous track “Last played.” Lists fall back to the last known online status.

Tap the **refresh button** in the upper-right corner of any Activity or Servers widget to request an update for all widgets of both kinds, across all sizes and member selections.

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
