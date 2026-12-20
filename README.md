<div align="center">

<img src="App/Brand.xcassets/PeekMark.imageset/PeekMark.svg" width="96" height="96" alt="CordPeek">

# CordPeek

**Discordの友だちが遊んでいるゲームや聴いている曲を、iPhoneのホーム画面で。**<br>
CordPeekは、ボイスチャンネルの参加者も確認できる非公式のDiscordウィジェットです。

[![Build IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml/badge.svg?branch=main)](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml)
[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-25262E?logo=apple&logoColor=white)](project.yml)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white)](App)
[![WidgetKit](https://img.shields.io/badge/WidgetKit-5554DC)](Widget)
[![GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-00694F)](LICENSE)

**[IPAの入手](#download) · [ウィジェットの設定](#setup) · [データの扱い](#privacy) · [ビルド](#build) · [English](README.en.md)**

<img src="docs/cover-ja.png" width="100%" alt="大サイズの4人のアクティビティ一覧、小サイズの個人とサーバー、中サイズの通話メンバー">

<sub>サンプルデータを使って、ウィジェットのSwiftUIビューを並べたプレビューです。</sub>

</div>

## できること

| サイズ | アクティビティ | サーバー |
| --- | --- | --- |
| 小 | 1人のゲーム名、経過時間、Spotifyの曲名 | 1件のバナーまたは2件のオンライン人数 |
| 中 | ゲームの詳細、ジャケット、アーティスト、再生位置 | 通話中のチャンネルと参加者 |
| 大 | お気に入りを最大4人まで一覧表示 | 公開メンバーを名前で絞り込み（最大5人） |

- Bot接続時は「サーバー」で全メンバーを検索できます。オフラインの人も含み、Botは別枠に表示します。ウィジェットのメンバー一覧は先頭5件です。
- お気に入りでは配信、視聴、カスタムステータスにも対応しています。ゲーム名とSpotifyの曲名を同時に表示できます。画像や経過時間は、ゲームや曲の情報に含まれる場合に表示します。
- 中サイズのサーバーウィジェットから通話中のチャンネルを開けます。参加はDiscord側で選べます。
- アプリは日本語・英語とライト・ダーク表示に対応します。ウィジェットごとに言語を選べます。

**受信箱はデザイン見本です。** DMや未読数の取得、既読操作には対応していません。

## アプリの画面

<p align="center">
  <a href="docs/screens/home-ja.png"><img src="docs/screens/home-ja.png" width="23%" alt="ホーム"></a>
  <a href="docs/screens/servers-ja.png"><img src="docs/screens/servers-ja.png" width="23%" alt="サーバー"></a>
  <a href="docs/screens/widgets-ja.png"><img src="docs/screens/widgets-ja.png" width="23%" alt="ウィジェット"></a>
  <a href="docs/screens/settings-ja.png"><img src="docs/screens/settings-ja.png" width="23%" alt="設定"></a>
</p>

Build 2の見本データをiPhone 17 Pro（iOS 26.2）のシミュレータで撮影しました。Build 6では未設定時に接続方法を表示します。画像を選ぶと拡大できます。 [ライトモードを見る](docs/screens/light-ja.png)

<a id="download"></a>

## IPAの入手とインストール

**iOS 17以降のiPhone** に対応しています。配布しているIPAは未署名の開発版です。インストール時にご自身のAppleアカウントで署名します。

**[v0.4.0 · Build 6 の実行結果](https://github.com/Crazy-ontyan/CordPeek/actions/runs/50619941217)** · [SHA-256](docs/build-6.sha256) · [対応するソース](https://github.com/Crazy-ontyan/CordPeek/tree/bcff3d0b5bcfc2e23f7443e9ee119552602af84b)

1. GitHubにログインし、実行結果の **Artifacts → CordPeek** からZIPをダウンロードします。保存期限が切れていたら、[Build IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) で緑のチェックが付いた新しいビルドを選ぶか、[ソースからビルド](#build)してください。
2. ZIPを展開し、`CordPeek.ipa` をiPhoneの「ファイル」に保存します。上のSHA-256は **Build 6の展開後のIPA** 用です。
3. [SideStore](https://sidestore.io/) の **My Apps → ＋** でIPAを選びます。拡張機能を削除するか聞かれたら、**保持**してください。削除するとウィジェットが使えません。

Build 6はGitHub Actionsでビルドとウィジェットの同梱を検証済みです。実機での動作は未確認です。

<a id="setup"></a>

## ウィジェットの設定

### 自分のBotを使う

[Botの設置手順](Bot/README.md) に沿って、DiscordとTailscaleに接続します。LanyardとDiscordの公開ウィジェットは不要です。

1. **ホーム → Botに接続** でBotのHTTPSアドレスを入力します。
2. **接続を確認 → 読み込んで保存** でサーバーを登録します。すでに同じBotを使っている場合、再接続は不要です。
3. **サーバー → メンバー** で名前の横の **☆** をタップします。**ホーム** にアクティビティが表示されます。**★** をもう一度タップすると解除できます。追加・解除にユーザーIDの入力やBotの再起動は不要です。
4. **ウィジェット** で種類とサイズを選び、**取得先とIDをまとめてコピー** します。ホーム画面でウィジェットを長押しして **ウィジェットを編集** を選び、ID欄にそのまま貼り付けます。お気に入りが5人以上の場合、大サイズは4人ずつ表示範囲を選べます。

お気に入りはiPhoneごとに保存されます。すでに設置したウィジェットの表示メンバーを変えるには、設定をもう一度コピーして貼り付けてください。

### 公開APIを使う

ユーザーIDやサーバーIDは、Discordの[開発者モード](https://support.discord.com/hc/ja/articles/206346498)をオンにするとコピーできます。

#### 友だちのゲームや曲を見る

標準の取得先は [Lanyard](https://github.com/Phineas/lanyard) です。表示できるのは、本人がLanyardで公開している情報に限られます。自分のAPIを使う場合は、[接続手順](docs/custom-api.md)を先に確認してください。

1. **ホーム → ＋** でDiscordのユーザーIDを入力します。複数人の場合はカンマか改行で区切り、最大4人まで保存できます。
2. **ウィジェット → アクティビティ** でサイズを選び、**ID・リンクをコピー** をタップします。
3. iPhoneのホーム画面にCordPeekを追加し、長押しして **ウィジェットを編集** からIDを貼り付けます。

#### サーバーの通話状況を見る

**サーバー → ＋** から、サーバーIDまたはチャンネルリンクを登録します。**ウィジェット → サーバー** で表示を選び、同じようにIDを貼り付けます。小サイズで2件並べる場合は、編集画面で **2件表示** をオンにします。

人数を表示するには、Discord側の[公開ウィジェット](https://docs.discord.com/developers/resources/guild#guild-widget-object)を有効にします。公開するとサーバー外からも情報を閲覧できます。非公開のまま使う場合は **ショートカットのみ** を選べます。

<a id="privacy"></a>

## データの扱いと更新

> [!IMPORTANT]
> アプリとホーム画面のウィジェットは設定を別々に保存します。Bot利用時は**取得先とIDをまとめてコピー**してください。取得先を省略すると、ユーザーIDはLanyardに、サーバーIDはDiscordに送信されます。

| 操作 | 送信先とデータ |
| --- | --- |
| アクティビティを更新 | Lanyardまたは指定したHTTPS APIにユーザーIDを送信 |
| サーバー情報を更新 | Discordの公開APIまたは設定したBotにサーバーIDを送信 |
| 画像を表示 | Discordの画像配信サービスやSpotifyの画像サーバーから取得 |

登録したID、独自APIのURL、表示設定は端末に保存します。Discordのパスワード、ユーザートークン、Botトークンの入力は不要です。Lanyardで公開した情報は、ユーザーIDを知る第三者も取得できます。

ウィジェットの[更新時刻はiOSが決めます](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)。経過時間が動いていても、曲の変更やゲーム終了の反映が遅れる場合があります。Bot接続時は約5分後の再取得をiOSにリクエストします。早く確認したい場合はウィジェットの更新ボタンをタップしてください。

アプリでホーム・サーバー・ウィジェットの各画面を開いている間は、BotがDiscordから変更を受け取ると表示中のデータを再取得します。アプリがバックグラウンドに移ると待機を終了します。標準の公開APIではアクティビティを約30秒、サーバーを約60秒ごとに更新します。ホームとサーバーは下に引いて手動更新もできます。

アクティビティには、その時点でDiscordがBotに送った情報を使います。過去のプレイ履歴や、フレンドだけに共有された情報は表示されない場合があります。[Discordの共有設定](https://support.discord.com/hc/ja/articles/7931156448919)も確認してください。

<a id="build"></a>

## ソースからビルド

macOSでXcode 26以降を選択し、[Homebrew](https://brew.sh/)から[XcodeGen](https://github.com/yonaskolb/XcodeGen)をインストールします。

```sh
git clone https://github.com/Crazy-ontyan/CordPeek.git
cd CordPeek
brew install xcodegen
bash build.sh
```

[ビルドスクリプト](build.sh)はテスト、Releaseビルド、[IPAの検査](Tests/check_ipa.py)を実行し、`build/CordPeek.ipa` を生成します。Macがない場合はフォーク先でGitHub Actionsを有効にし、**Actions → Build IPA → Run workflow** を実行できます。

## 不具合報告・開発への参加

[Issues](https://github.com/Crazy-ontyan/CordPeek/issues) にiOSのバージョン、ビルド番号、表示サイズ、再現手順を添えてください。画像を添付するときは、ユーザーIDや非公開のチャンネル名、APIのURLを隠してください。プルリクエストには、変更点と確認した動作を記載してください。

## ライセンス

CordPeekは **[GNU General Public License v3.0 only](LICENSE)**（`GPL-3.0-only`）で公開しています。再配布時は、ライセンス本文と[第三者の権利・クレジット](THIRD_PARTY_NOTICES.md)をご確認ください。

CordPeekは独立した非公式プロジェクトです。Discord、Spotify、Appleによる提供・承認を受けたものではありません。
