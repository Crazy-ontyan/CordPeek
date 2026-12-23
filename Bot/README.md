# CordPeek Bot

サーバー管理者向けのセットアップです。アプリを使うだけなら、管理者から受け取った登録用URLを **設定 → サーバーを追加** に貼り付けてください。

## Discordの準備

1. [Developer Portal](https://discord.com/developers/applications) でBotを作成し、Presence Intent と Server Members Intent を有効にします。
2. 受信箱を使う場合だけ Message Content Intent を有効にします。
3. 対象サーバーにBotを招待します。必要なチャンネルだけに「チャンネルを見る」を許可します。受信箱には「メッセージ履歴を読む」も必要です。管理者権限は不要です。

## Linuxでのセットアップ

Python 3.11以上、venv、pip、systemdが必要です。1つのBotと専用のHTTPSホストで複数のDiscordサーバーを扱えます。

```sh
sudo bash Bot/install.sh
sudo cordpeek-setup
```

対話画面でHTTPSの公開元、受信箱の有無、対象チャンネルID、サーバーID、Botトークンを指定します。トークンはサーバーにだけ保存します。受信箱はチャンネルIDを指定するとその範囲に限定されます。空欄の場合は個々の権限で判定します。親チャンネルを許可すると、その中で権限のある進行中のスレッドも対象です。

専用ホストのHTTPSリバースプロキシから同じマシンの `127.0.0.1:8788` に転送してください。Authorizationヘッダーを保持し、リダイレクト、キャッシュ、ヘッダーや本文の記録を無効にします。他のポートを公開しないでください。認証なしの `/v1/config` が401を返すことを確認します。

```sh
sudo systemctl status cordpeek
sudo cordpeek-invite
```

登録用URLは10分間、1回限り有効です。新しく発行すると前の未使用URLは無効になります。登録する本人だけに安全な方法で渡してください。URLのコピーや画面共有には注意してください。

## 複数サーバー

セットアップでは既定のサーバーIDを指定します。自動検出の質問に `y` と答えると、今後Botを招待したサーバーも自動で候補に加わります。既存環境では設定ファイルに `DISCOVER_GUILDS=1` を追加してサービスを再起動します。既定では指定した1サーバーだけが対象です。中継を使う場合は [許可する経路](../Worker/README.md) も更新します。

**登録済みの全端末が、追加したサーバーのメンバー一覧、共有アクティビティ、許可された全員向けチャンネルを閲覧できます。** 参加先ごとに閲覧者を分けたい場合は自動検出を有効にせず、接続先を分けてください。チャンネルIDの許可リストは全サーバーに共通です。アプリでは「サーバーを追加」から登録済みのBotを選び、追加するサーバー名をタップします。

## 本人確認と通話

受信箱を有効にして登録用URLを設定すると、Botは対象サーバーに `/cordpeek` を登録します。Botの招待とアプリコマンドの利用権限を確認してください。本人とBotが見られる通話を表示します。投稿を取得するには両者に履歴参照権限も必要です。

以前の版から更新するときは `sudo bash Bot/install.sh` を実行し、中継があれば [対応する経路](../Worker/README.md) を更新してください。リバースプロキシで `X-CordPeek-Code` と `X-CordPeek-Member` を転送し、ログには保存しないでください。Botの通話情報は投稿取得のチャンネル許可リストとは別に判定します。

## Access model

A bot instance serves its primary guild by default. Enabling discovery extends shared access to every joined guild, including future joins. An enrolled device can access the roster, shared activity and public channels. Personal access additionally requires a private code issued to the member in Discord. A successful exchange invalidates the previous personal key for that member in that guild only. The service stores only a digest per member under its protected state directory. Use `/cordpeek unlink:True` to revoke a personal link. Removing the state files with the service stopped revokes all personal links. A device’s channel selection and mention filters control its display. Configure the server’s channel allowlist to limit access for every device. Issue invitations only to people entitled to that entire scope.

A successful enrollment stores a shared service key in the device keychain. To revoke all devices, stop the service, rotate the key in the protected pairing file, update any optional gateway verifier, restart the service and enroll trusted devices again. Removing an entry on one phone does not revoke other copies. Never share the pairing file, Discord token or enrollment links in issues or logs.

The service keeps current presence in memory. Global profile banners are cached for five minutes. Opening a subscribed inbox requests up to 30 recent channel messages and returns up to 500 characters per message. The bot does not retain a message archive. Use `python -m unittest discover -s Bot` in an environment with the pinned dependencies to run offline tests.
