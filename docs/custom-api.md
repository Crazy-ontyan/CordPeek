# 接続先とアクティビティAPI

[English](#english) · [CordPeek](../README.md)

アプリの **設定 → サーバーを追加** で管理者が発行した登録用URLかBotのHTTPS URLを登録します。[Botのセットアップ](../Bot/README.md) を参照してください。サーバーごとにお気に入りを設定できます。[Lanyard](https://github.com/Phineas/lanyard) のユーザーIDは「設定 → LanyardのユーザーIDを管理」に登録します。

手動設定のアクティビティウィジェットで互換APIに接続する場合は「アプリと自動連携」をオフにし、取得先に `https://example.org/v1/users` の形式でHTTPS URLを指定してください。認証情報や招待コードはこの欄には入力しません。取得先が空欄の場合はLanyardを使います。

<a id="english"></a>

## Custom activity API

Use **Settings → Add Server** for the [bot](../Bot/README.md) registration URL. Manage Lanyard IDs separately. For a manual Activity widget, turn off Sync with App and enter an HTTPS endpoint such as `https://example.org/v1/users`. A source pasted together with an ID takes priority. An empty source uses Lanyard. Keep credentials and invitation links out of the manual widget fields.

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
