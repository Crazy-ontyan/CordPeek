# 独自APIの設定

[English](#english) · [CordPeek](../README.md)

CordPeekは標準で[Lanyard](https://github.com/Phineas/lanyard)にユーザーIDを送信します。自分で用意した互換APIを使う場合は、次の順番で設定します。同梱の[個人用Bot](../Bot/README.md)を使う場合は「Botに接続」から登録できます。

1. iPhoneから到達できるHTTPSのベースURLを用意します。例は `https://example.org/v1/users` です。
2. アプリの **設定 → アクティビティ連携 → 取得先** にURLを保存します。お気に入りにIDがあると、保存直後から新しい取得先に送信されます。
3. ウィジェットの **アプリと自動連携** をオンにすると、同じ取得先とお気に入りが反映されます。手動で固定する場合は、取得先のURLを先に入力します。

> [!WARNING]
> 自動連携ではアプリの設定を使います。手動設定でIDと取得先をまとめて貼り付けると、その取得先が優先されます。取得先が空欄の場合はLanyardを使います。ユーザー名・パスワード・クエリ・フラグメントをURLに含めることはできません。Botトークンはサーバーだけで管理してください。

CordPeekはURLの末尾にユーザーIDを付けて `GET` します。認証ヘッダーは送りません。非公開データを扱う場合は、VPNなどで接続元を制限し、インターネット全体から読める状態にしないでください。この設定はアクティビティに適用されます。サーバー情報は別途設定したBotまたはDiscord、画像は各配信元から取得します。

<a id="english"></a>

## Custom activity API

By default CordPeek sends Discord user IDs to [Lanyard](https://github.com/Phineas/lanyard). You can point it to a compatible service you operate. For the included [personal bot](../Bot/README.md#en), use Connect Bot instead.

1. Set up an HTTPS base URL reachable from the iPhone, such as `https://example.org/v1/users`.
2. In **Settings → Activity Connection → Source**, save the URL. Saved favorites are sent to the new endpoint immediately.
3. Enable **Sync with App** in Edit Widget to follow the app’s source and favorites. For manual settings, enter the custom API URL before entering IDs.

When sync is off, a source pasted together with the ID takes priority. Without either source, the widget uses Lanyard. Do not put credentials, query strings, fragments, or bot tokens in the URL. Keep bot credentials on your server. Requests have no authorization header, so restrict access to private data at the network layer, for example with a VPN. Server data comes from the bot or Discord. Images load directly from their providers.

## GET /v1/users/{id}

[実装 / Implementation](../Shared/Activity.swift) · [Lanyard API](https://github.com/Phineas/lanyard#api-docs)

HTTP 200 で返す最小構成の例です。IDはリクエストと同じ文字列を使います。ゲームと音楽の開始・終了時刻はUnixミリ秒です。

Example of a minimal HTTP 200 response. Return the requested ID as a string. Use Unix milliseconds for game and music timestamps.

```json
{
  "success": true,
  "data": {
    "discord_user": {
      "id": "123456789012345678",
      "username": "example"
    },
    "discord_status": "online",
    "activities": [],
    "listening_to_spotify": false,
    "spotify": null
  }
}
```

音楽は `activities` に `type: 2`（Listening）で渡します。`name` はアプリ名、`details` は曲名、`state` はアーティスト名です。`assets.large_image` にDiscordの画像キー、`timestamps.start` と `timestamps.end` に再生時刻を指定できます。上の例の `spotify` と `listening_to_spotify` はそのままで構いません。

For music, add an entry to `activities` with `type: 2` (Listening). Use `name` for the player, `details` for the title, and `state` for the artist. Optionally include a Discord image key in `assets.large_image` and playback times in `timestamps.start` and `timestamps.end`. For other players, keep the Spotify fields as shown above.

| HTTP | 表示 | Meaning |
| --- | --- | --- |
| 404 | 対象IDを確認 | Check configured IDs |
| 503 | Botの接続を確認 | Check bot connection |
| 429 | 時間をおいて再試行 | Rate limited |
| その他のエラー | 取得できません | Request or decoding failed |
