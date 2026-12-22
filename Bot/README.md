# CordPeek Bot

[日本語](#ja) · [English](#en) · [CordPeek](../README.md)

<a id="ja"></a>

## R330などのLinuxサーバーに設置する

1つのDiscordサーバーのメンバー一覧と、iPhoneで選んだメンバーがサーバーで共有中のアクティビティを表示する個人用Botです。Discordの公開ウィジェットやLanyardへの参加は不要です。iPhoneとBotのマシンを同じTailscaleアカウントで接続してください。

### 1. Discordで準備する

1. [Discord Developer Portal](https://discord.com/developers/applications) で **New Application** を選びます。**Bot → Privileged Gateway Intents** で **Presence Intent** と **Server Members Intent** をオンにして保存します。Message Contentは不要です。
2. **Installation** で **Guild Install** を有効にし、スコープに **bot**、権限に **View Channels** を指定します。Install Linkを開き、対象のサーバーに追加します。管理者権限、発言、通話への接続は不要です。[Discordの公式手順](https://docs.discord.com/developers/quick-start/getting-started)
3. Discordの[開発者モード](https://support.discord.com/hc/ja/articles/206346498)で、サーバーIDをコピーします。BotのIDやチャンネルIDとは異なります。
4. Bot画面でトークンを取得します。トークンは下記のサーバー側の入力欄だけで使います。既存Botのトークンを再発行すると以前のトークンは無効になります。

### 2. 専用ゲストにインストールする

Debian 13、systemd、Python 3.13で動作確認しています。Proxmoxでは非特権LXCに1コア、512MB、4GBとネットワーク接続を用意します。systemd用のNestingと、[Tailscale用の /dev/net/tun](https://tailscale.com/docs/features/containers/lxc/lxc-unprivileged) を有効にします。以下はゲスト内のrootシェルで実行します。

```sh
apt-get update
apt-get install -y ca-certificates curl git python3-venv
git clone https://github.com/Crazy-ontyan/CordPeek.git
cd CordPeek/Bot
bash install.sh
```

[TailscaleのDebian用パッケージ](https://pkgs.tailscale.com/stable/#debian-trixie) をゲストにインストールし、以下を実行します。iPhoneで使う本人のアカウントでログインします。タグ付きノードは使えません。HTTPSとMagicDNSを有効にします。

```sh
tailscale up --accept-dns=false --accept-routes=false
tailscale serve --bg http://127.0.0.1:8787
/usr/local/bin/cordpeek-setup
```

セットアップ画面でサーバーIDとBotトークンを入力します。入力中のトークンは非表示です。設定はゲストの `/etc/cordpeek.env` に所有者だけが読める状態で保存されます。ユーザーIDの設定は不要です。更新する場合はソースを更新して `bash install.sh` を再度実行します。

### 3. iPhoneから接続する

1. iPhoneでTailscaleを接続し、TailscaleのDNSを有効にします。CordPeek v0.4.0以降で **ホーム → Botに接続** を開きます。
2. セットアップに表示された `https://マシン名.ネットワーク名.ts.net` を入力し、**接続を確認 → 読み込んで保存** を選びます。2件目はDiscordの公開APIを使います。
3. **サーバー → メンバー** で **☆** をタップしてお気に入りに追加します。ホームでゲームやSpotifyを確認できます。**★** をタップすると解除されます。お気に入りは端末に保存されます。
4. v0.5.0以降では、アプリを一度開き **ウィジェット → アプリと自動連携** を確認します。ホーム画面に追加したウィジェットはお気に入りの変更を自動で読み込みます。

### 取得範囲と確認方法

- v0.3.0以降はアプリを開いている間にBotからの変更通知を待ちます。Botを旧版から更新する場合はソースを更新し、Botディレクトリでインストールスクリプトを再実行します。既存のトークンと設定は引き継がれます。旧版の USER_IDS は初回取り込み用の候補です。同じBotとサーバーへの再接続では、このiPhoneで選んだお気に入りを保持します。

- オンライン人数はBot以外の合計です。サーバー一覧にはオフラインを含む全メンバーのID、名前、アバター、状態、共有されたゲーム名と通話状況が含まれます。Botは別枠です。Tailscaleで認証された所有者は、そのサーバーに在籍中の一般メンバーが共有するアクティビティを個別に取得できます。Botアカウント、脱退者、サーバー外のユーザーは対象外です。通話はBotと全員ロールの両方から見えるボイスチャンネルが対象です。Discordで共有されていない曲や画像、非表示のプレイ情報は取得できません。[Discordのアクティビティ共有設定](https://support.discord.com/hc/ja/articles/7931156448919) はサーバーごとに確認できます。
- [Discord Gateway](https://docs.discord.com/developers/events/gateway) の現在の状態をメモリに保持します。メッセージ本文、DM、未読数は取得せず、行動履歴は保存しません。
- APIはループバックだけで待ち受けます。8787番は[Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve) のログイン情報を照合し、ペアリング用の鍵を扱います。Funnelや外部プロキシに接続しないでください。同じゲストでは信頼できるプロセスだけを動かしてください。[Cloudflare連携](../Worker/README.md) は別の8788番で専用キーを検証します。
- `systemctl status cordpeek` と `curl http://127.0.0.1:8787/health` で接続を確認できます。503ならBotの招待先・サーバーID・Intents、404ならサーバーへの在籍と対象がBotでないこと、403ならTailscaleのログインを確認します。起動失敗時は `journalctl -u cordpeek -n 20` を確認します。ログや環境設定をそのまま公開しないでください。

<a id="en"></a>

## Set up a personal bot

Use a dedicated Debian 13 guest. For Proxmox, use an unprivileged container with nesting and a [TUN device](https://tailscale.com/docs/features/containers/lxc/lxc-unprivileged). Connect one guild and choose members on your iPhone.

1. In the [Discord Developer Portal](https://discord.com/developers/applications), create an application. Enable **Presence Intent** and **Server Members Intent** on the Bot page. Install it in your guild using the bot scope and **View Channels** permission. Copy the guild ID in Developer Mode.
2. Run the two shell blocks above as root inside the guest. Install [Tailscale](https://pkgs.tailscale.com/stable/#debian-trixie) before the second block. Use the same untagged account as your iPhone. Enable HTTPS and MagicDNS. Enter the guild ID and bot token at the setup prompts. The token stays in a root-only file on the guest. User IDs are no longer required.
3. With Tailscale connected and DNS enabled on the iPhone, open **Home → Connect Bot**, paste the displayed HTTPS origin and tap **Test Connection → Import and Save**. The second server uses Discord’s public API.
4. In **Servers → Members**, tap **☆** to add a favorite, or **★** to remove one. Favorites are local to the iPhone and survive reconnecting to the same bot and guild. Earlier USER_IDS entries are optional initial suggestions.
5. In v0.5.0 or later, launch the app once and check **Widgets → Linked to the app**. Linked widgets follow changes to your favorites automatically.

Version 0.3.0 listens for Discord changes in the foreground. After pulling the latest source, rerun the installer in the Bot directory to upgrade the service and keep existing settings.

On individual activity requests, the bot prefers a member’s server-specific banner. Otherwise it looks up the global banner via Discord’s Get User endpoint and caches the result for five minutes, including missing images. A failed lookup leaves the background plain and can be retried after 30 seconds. Listing the server does not fetch every member’s profile.

The online total excludes bots. The roster includes IDs, display names, avatars, avatar decoration asset IDs, statuses, shared game names and visible voice participation for all members, including offline accounts. Bots are listed separately. The authenticated Tailscale owner can request shared activity for any current human member of this guild. Accounts outside the guild and bots are excluded. Only voice channels visible to both the bot and the everyone role are listed. The service keeps current state in memory and does not collect messages or activity history. Keep port 8787 behind [Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve) on a trusted guest. Other local processes can supply identity headers. [Optional Cloudflare access](../Worker/README.md) uses a separate bearer-authenticated listener on port 8788. Check `systemctl status cordpeek` and `curl http://127.0.0.1:8787/health` if the connection fails.
