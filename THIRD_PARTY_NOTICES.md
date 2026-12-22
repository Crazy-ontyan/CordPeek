# CordPeek — Licensing and credits

## CordPeek

Copyright © 2026 Crazy-ontyan and CordPeek contributors

SPDX-License-Identifier: GPL-3.0-only

CordPeek is free software. You may redistribute and modify it under version 3 only of the GNU General Public License as published by the Free Software Foundation. It is distributed without any warranty, including the implied warranties of merchantability or fitness for a particular purpose. See the full [license](LICENSE).

This applies to the original CordPeek source code, build scripts, documentation, and sample artwork in this repository, subject to the notices below. The source and build instructions for the ad hoc signed v0.8.6 Build 19 IPA are available at [commit fd072a2](https://github.com/Crazy-ontyan/CordPeek/tree/fd072a2056fb925fdff0e23e5743a7f169c48b8c).

## Optional bot

The server installs [discord.py](https://github.com/Rapptz/discord.py) and [aiohttp](https://github.com/aio-libs/aiohttp) separately. Tailscale runs on the server and iPhone. Optional Cloudflare connectivity uses a hosted Worker and a separately installed [cloudflared](https://github.com/cloudflare/cloudflared) connector. These dependencies are not bundled in the IPA.

## External services and platform resources

- **Discord** supplies public [server widget data](https://docs.discord.com/developers/resources/guild#guild-widget-object), avatars, avatar decorations, profile and server banners, and activity images. CordPeek is not an official Discord client.
- **[Lanyard](https://github.com/Phineas/lanyard)** supplies public presence data by default. The app calls the API. This repository does not bundle the Lanyard server.
- **Spotify** track metadata and cover art may appear in shared activity. CordPeek does not stream audio. The artwork in the bundled demos is illustrative.
- **Apple** provides [SF Symbols](https://developer.apple.com/sf-symbols/) and [system fonts](https://developer.apple.com/fonts/system-fonts/) through the operating system. The app references them at runtime. It does not redistribute the Apple font files or the SF Symbols library.

Third-party names, trademarks, and content fetched from these services remain subject to their respective owners’ rights and terms. The CordPeek license does not grant rights to them.

## Preview and design credits

The browser preview uses design guidance and CSS conventions from [Apple Design Skill](https://github.com/dickwu/apple-design-skill/tree/eb3fb3a0dccdd957c53a48a28c258cd9163d942b). Its MIT notice follows.

```text
MIT License

Copyright (c) 2026 Peilin Wu

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
