# CordPeek Bot

サーバー管理者向けのセットアップです。アプリを使うだけなら、管理者から受け取った登録用URLを **設定 → サーバーを追加** に貼り付けてください。

## Discordの準備

1. [Developer Portal](https://discord.com/developers/applications) でBotを作成し、Presence Intent と Server Members Intent を有効にします。
2. 受信箱を使う場合だけ Message Content Intent を有効にします。
3. 対象サーバーにBotを招待します。必要なチャンネルだけに「チャンネルを見る」を許可します。受信箱には「メッセージ履歴を読む」も必要です。管理者権限は不要です。

## Linuxでのセットアップ

Python 3.11以上、venv、pip、systemdが必要です。Botの1インスタンスにつき、1つのDiscordサーバーと専用のHTTPSホストを使います。

```sh
sudo bash Bot/install.sh
sudo cordpeek-setup
```

対話画面でHTTPSの公開元、受信箱の有無、対象チャンネルID、サーバーID、Botトークンを指定します。トークンはサーバーにだけ保存します。受信箱はチャンネルIDを指定するとその範囲に限定されます。空欄の場合も、Botと全員が閲覧・履歴参照できる年齢制限のないテキストチャンネルだけが対象です。

専用ホストのHTTPSリバースプロキシから同じマシンの `127.0.0.1:8788` に転送してください。Authorizationヘッダーを保持し、リダイレクト、キャッシュ、ヘッダーや本文の記録を無効にします。他のポートを公開しないでください。認証なしの `/v1/config` が401を返すことを確認します。

```sh
sudo systemctl status cordpeek
sudo cordpeek-invite
```

登録用URLは10分間、1回限り有効です。新しく発行すると前の未使用URLは無効になります。登録する本人だけに安全な方法で渡してください。URLのコピーや画面共有には注意してください。

## Access model

A bot instance serves one guild. Each enrolled device can access the roster, members’ shared activity and all eligible inbox channels on that instance. A device’s channel selection and mention filters control its display. Configure the server’s channel allowlist to limit access for every device. Issue invitations only to people entitled to that entire scope.

A successful enrollment stores a shared service key in the device keychain. To revoke all devices, stop the service, rotate the key in the protected pairing file, update any optional gateway verifier, restart the service and enroll trusted devices again. Removing an entry on one phone does not revoke other copies. Never share the pairing file, Discord token or enrollment links in issues or logs.

The service keeps current presence in memory. Global profile banners are cached for five minutes. Opening a subscribed inbox requests up to 30 recent channel messages and returns up to 500 characters per message. The bot does not retain a message archive. Use `python -m unittest discover -s Bot` in an environment with the pinned dependencies to run offline tests.
