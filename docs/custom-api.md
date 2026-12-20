# 独自APIの設定

[English](#english) · [CordPeek](../README.md)

CordPeekは標準で[Lanyard](https://github.com/Phineas/lanyard)にユーザーIDを送信します。自分で用意した互換APIを使う場合は、次の順番で設定します。サーバーやDiscord Botの実装はこのリポジトリに含まれません。

1. iPhoneから到達できるHTTPSのベースURLを用意します。例は `https://example.org/v1/users` です。
2. アプリの **設定 → アクティビティ連携 → 取得先** にURLを保存します。お気に入りにIDがあると、保存直後から新しい取得先に送信されます。
3. ホーム画面の各アクティビティを長押しし、**ウィジェットを編集 → 自分のAPIのURL** に同じURLを入力します。その後にユーザーIDを指定します。登録済みのウィジェットも個別に変更してください。

> [!WARNING]
> URLを空欄にするとLanyardを使います。アプリとウィジェットは設定を共有しません。ユーザー名・パスワード・クエリ・フラグメントをURLに含めることはできません。Botトークンはサーバーだけで管理してください。

CordPeekはURLの末尾にユーザーIDを付けて `GET` します。認証ヘッダーは送りません。非公開データを扱う場合は、VPNなどで接続元を制限し、インターネット全体から読める状態にしないでください。独自APIの設定はアクティビティだけに適用されます。Discordのサーバー情報や画像は各配信元から直接取得します。

<a id="english"></a>

## Custom activity API

By default CordPeek sends Discord user IDs to [Lanyard](https://github.com/Phineas/lanyard). You can point it to a compatible service you operate. No backend or Discord bot is included.

1. Set up an HTTPS base URL reachable from the iPhone, such as `https://example.org/v1/users`.
2. In **Settings → Activity Connection → Source**, save the URL. Saved favorites are sent to the new endpoint immediately.
3. In **Edit Widget → Custom API URL**, set the same URL on each Activity widget before entering any IDs. Update existing widgets separately.

A blank URL uses Lanyard. Do not put credentials, query strings, fragments, or bot tokens in the URL. Keep bot credentials on your server. Requests have no authorization header, so restrict access to private data at the network layer, for example with a VPN. Server data and images still load directly from their respective providers.

## GET /v1/users/{id}

[実装 / Implementation](../Shared/Activity.swift) · [Lanyard API](https://github.com/Phineas/lanyard#api-docs)

HTTP 200 で返す最小構成の例です。IDはリクエストと同じ文字列を使います。ゲームとSpotifyの開始・終了時刻はUnixミリ秒です。

Example of a minimal HTTP 200 response. Return the requested ID as a string. Use Unix milliseconds for game and Spotify timestamps.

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

| HTTP | 表示 | Meaning |
| --- | --- | --- |
| 404 | 取得先で未公開 | No public profile |
| 429 | 時間をおいて再試行 | Rate limited |
| その他のエラー | 取得できません | Request or decoding failed |
