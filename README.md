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

<img src="docs/cover-ja.png" width="100%" alt="4人のアクティビティ一覧、個人のゲームと音楽、バナー未設定のサーバー、3人のサーバー一覧">

<sub>Build 19のSwiftUIプレビューです。Soraだけに見本のプロフィールバナーを設定しています。</sub>

</div>

## できること

| サイズ | アクティビティ | サーバー |
| --- | --- | --- |
| 小 | 1人のゲーム名、経過時間、再生中の曲名 | 1件のバナーまたは2件のオンライン人数 |
| 中 | ゲームの詳細、ジャケット、アーティスト、再生位置 | 最大3人の名前とゲーム名・曲名・オンライン状態 |
| 大 | お気に入りを最大4人まで一覧表示 | 中と同じ情報を最大5人まで表示。名前で絞り込み可能 |

- Bot接続時は「サーバー」で全メンバーを検索できます。オフラインの人も含み、Botは別枠に表示します。長い表示名は末尾を省略し、状態やアクティビティの表示を優先します。
- サーバーアイコンとバナーはBotから取得します。バナーはアプリのサーバー画面とウィジェットの背景に静止画で表示します。バナーがないときは単色、アイコンがないときは頭文字を使います。
- アプリとウィジェットには、Discordのアバターデコレーションを静止画で表示します。Bot接続時はサーバー専用の装飾を優先します。装飾がない場合や画像を取得できない場合は、アバターだけを表示します。
- プロフィールバナーはホームのアクティビティカード上部と、アクティビティウィジェットの名前の背景（小・中）または各メンバーの行（大）に静止画で表示します。サーバー専用のバナーがあれば優先し、画像がなければ単色になります。通常のバナーの変更は、Botの5分間のキャッシュが切れた後の更新で反映されます。
- お気に入りでは配信、視聴、カスタムステータスにも対応しています。ホームには現在のアクティビティをまとめて表示します。「アクティビティ」ウィジェットはゲーム、音楽、ステータスの順で1人につき上位2件を表示します。画像や経過時間は、ゲームや曲の情報に含まれる場合に表示します。
- ホームと「アクティビティ」ウィジェットでは、Spotify、Apple Music、YouTube MusicなどからDiscordに共有された曲名とアーティスト名を表示します。画像があればジャケット、開始・終了時刻があれば再生バーも表示します。音楽（Listening）として共有された曲はアプリを問わず表示できます。「プレイ中（Playing）」として共有される場合は、一部の音楽アプリに対応しています。
- Bot接続時の「サーバー」ウィジェット（中・大）は、ゲーム名、音楽、オンライン状態の順に1件を表示します。音楽は曲名を優先し、曲名がなければアーティスト名を表示します。長い曲名は1行で末尾を省略します。カスタムステータスは表示しません。
- サーバー一覧はオンライン（退席中・取り込み中を含む）を優先し、同じ区分では★を先に表示します。小サイズのアイコンはオンライン中のメンバーが対象です。
- **設定 → テーマ** で「システムに合わせる」「ライト」「ダーク」を選べます。選択は次回起動時も保持されます。ウィジェットはダーク表示で、言語は個別に日本語・英語から選べます。

**受信箱はデザイン見本です。** DMや未読数の取得、既読操作には対応していません。

## アプリの画面

<p align="center">
  <a href="docs/screens/home-ja.png"><img src="docs/screens/home-ja.png" width="23%" alt="ホーム"></a>
  <a href="docs/screens/servers-ja.png"><img src="docs/screens/servers-ja.png" width="23%" alt="サーバー"></a>
  <a href="docs/screens/widgets-ja.png"><img src="docs/screens/widgets-ja.png" width="23%" alt="ウィジェット"></a>
  <a href="docs/screens/settings-ja.png"><img src="docs/screens/settings-ja.png" width="23%" alt="設定"></a>
</p>

Build 19の見本データをiPhone 17 Pro（iOS 26.2）のシミュレータで撮影しました。画像を選ぶと拡大できます。ライトモードの [ホーム](docs/screens/light-ja.png) と [サーバー](docs/screens/servers-light-ja.png) も確認できます。

<a id="download"></a>

## IPAの入手とインストール

**iOS 17以降のiPhone** に対応しています。配布IPAにはApp Groupsの指定を残すための仮署名が付いています。インストール時にご自身のAppleアカウントで再署名します。

**[v0.8.6 · Build 19 の実行結果](https://github.com/Crazy-ontyan/CordPeek/actions/runs/51066447406)** · [SHA-256](docs/build-19.sha256) · [対応するソース](https://github.com/Crazy-ontyan/CordPeek/tree/fd072a2056fb925fdff0e23e5743a7f169c48b8c)

1. GitHubにログインし、実行結果の **Artifacts → CordPeek** からZIPをダウンロードします。保存期限が切れていたら、[Build IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) で緑のチェックが付いた新しいビルドを選ぶか、[ソースからビルド](#build)してください。
2. ZIPを展開し、`CordPeek.ipa` をiPhoneの「ファイル」に保存します。上のSHA-256は **Build 19の展開後のIPA** 用です。
3. [SideStore](https://sidestore.io/) の **My Apps → ＋** でIPAを選びます。拡張機能を削除するか聞かれたら、**保持**してください。削除するとウィジェットが使えません。

Build 19はGitHub Actionsでビルドとウィジェットの同梱を検証済みです。実機での動作は未確認です。

<a id="setup"></a>

## ウィジェットの設定

### 自分のBotを使う

[Botの設置手順](Bot/README.md) に沿って、DiscordとTailscaleに接続します。LanyardとDiscordの公開ウィジェットは不要です。

1. **ホーム → Botに接続** でBotのHTTPSアドレスを入力します。
2. **接続を確認 → 読み込んで保存** でサーバーを登録します。すでに同じBotを使っている場合、再接続は不要です。
3. **サーバー → メンバー** で名前の横の **☆** をタップします。**ホーム** にアクティビティが表示されます。**★** をもう一度タップすると解除できます。追加・解除にユーザーIDの入力やBotの再起動は不要です。
4. アップデート後はCordPeekを一度開きます。**ウィジェット** タブに **アプリと自動連携** が表示されたら、ホーム画面にウィジェットを追加します。お気に入りと取得先は自動で反映されます。

#### Cloudflare経由でVPNなしで使う

[Cloudflare側の準備](Worker/README.md) が済んだら、初回はiPhoneをTailscaleに接続します。**設定 → Botに接続** で既存の `.ts.net` のURLをそのまま使い、**Cloudflareを優先 → 接続を確認 → 読み込んで保存** の順に進みます。同じサーバーのお気に入りは引き継がれます。保存後はTailscaleを切断してホームを下に引くと動作を確認できます。

アプリとウィジェットは専用キーを端末内の共有キーチェーンに保存します。CloudflareがHTTPS通信を処理し、メンバー情報やアクティビティが経由します。通信エラー、HTTP 429、サーバーエラーではTailscaleに再試行します。予備経路の利用にはiPhoneでTailscaleの接続が必要です。Tailscaleのみに戻す場合は、接続後に同じ画面でスイッチをオフにして再度確認・保存します。

### ウィジェットごとに表示を変える

ホーム画面で長押しして **ウィジェットを編集** を開きます。

- **アクティビティ・小／中** で1人を固定するには、**アプリと自動連携** をオン、**お気に入りをランダム表示** をオフにし、**表示する人** から名前を選びます。お気に入りの順番が変わっても同じ人を表示します。その人をお気に入りから外したら、ここで選び直してください。
- **お気に入りをランダム表示** をオンにすると、約5分おきに切り替える予定をiOSに渡します。Botから状態を取得できる場合はオンラインの人を優先して一巡します。お気に入りが1人ならその人を表示します。
- **アクティビティ・大** は **アプリと自動連携** と **個別に選ぶ** をオンにし、**1人目** から **4人目** の欄でお気に入りを名前で選べます。ウィジェットごとに別の組み合わせを保存できます。空欄、重複、お気に入りから外した人は飛ばし、選んだ人の中でオンラインの人を先に表示します。
- 以前のグループ表示を使うには **個別に選ぶ** をオフにします。**表示位置** の「1」はお気に入りの1〜4人目、「2」は5〜8人目です。
- **サーバー** は通常1件目を使います。2件目だけを見るには「2件目を表示」、小サイズで両方見るには「2件表示」をオンにします。
- **手動で固定** したい場合は「アプリと自動連携」をオフにして、アプリの「手動で固定する」から設定をコピーしてください。

### アプリを閉じたときに更新する（iOS 27）

1. iPhoneの「ショートカット」で新しいショートカットを作成し、**CordPeekのウィジェットを更新** を追加します。
2. 編集画面の **オートメーション → アプリ** で、Discordなど対象のアプリを選びます。
3. **閉じている** だけを選び、通知と実行前の確認をオフにして保存します。

[選んだアプリを閉じるか別のアプリに切り替える](https://support.apple.com/ja-jp/guide/shortcuts/apde31e9638b/ios)と、CordPeekを開かずに「アクティビティ」と「サーバー」の更新をリクエストします。プッシュ通知やBotの追加設定は不要です。表示が変わるタイミングはiOSが決めます。

### 公開APIを使う

ユーザーIDやサーバーIDは、Discordの[開発者モード](https://support.discord.com/hc/ja/articles/206346498)をオンにするとコピーできます。

#### 友だちのゲームや曲を見る

標準の取得先は [Lanyard](https://github.com/Phineas/lanyard) です。表示できるのは、本人がLanyardで公開している情報に限られます。自分のAPIを使う場合は、[接続手順](docs/custom-api.md)を先に確認してください。

1. **ホーム → ＋** でDiscordのユーザーIDを入力します。複数人の場合はカンマか改行で区切り、最大4人まで保存できます。
2. ホーム画面にCordPeekの「アクティビティ」を追加します。自動連携を使う場合はウィジェットへのID入力は不要です。

#### サーバーのメンバーを見る

**サーバー → ＋** からサーバーIDかチャンネルリンクを登録し、ホーム画面に「サーバー」を追加します。公開APIの匿名IDでは個人のお気に入りを判別できません。

人数を表示するには、Discord側の[公開ウィジェット](https://docs.discord.com/developers/resources/guild#guild-widget-object)を有効にします。公開するとサーバー外からも情報を閲覧できます。非公開のまま使う場合は **ショートカットのみ** を選べます。

<a id="privacy"></a>

## データの扱いと更新

> [!IMPORTANT]
> 自動連携には本体と拡張機能に共通のApp Groupが必要です。「共有設定を確認」と出る場合は再署名時の権限を確認してください。手動設定で取得先を省略すると、ユーザーIDはLanyardに、サーバーIDはDiscordに送信されます。

| 操作 | 送信先とデータ |
| --- | --- |
| アクティビティを更新 | Lanyardまたは指定したHTTPS APIにユーザーIDを送信 |
| サーバー情報を更新 | Discordの公開APIまたは設定したBotにサーバーIDを送信 |
| サーバー一覧の音楽を確認 | 表示対象のうちゲーム名がないオンラインのメンバーのIDを設定したBotに送信（中は最大3人、大は最大5人） |
| 画像を表示 | Discordの画像配信サービスやSpotifyの画像サーバーから取得 |

登録したID、お気に入りの表示名とユーザー名、独自APIのURL、表示設定は端末に保存します。名前の選択画面にはアプリで取得済みの情報を使います。Discordのパスワード、ユーザートークン、Botトークンの入力は不要です。Lanyardで公開した情報は、ユーザーIDを知る第三者も取得できます。

曲の終了時刻が届くと、終了の約3秒後を目安に次の曲を取得するようiOSにリクエストします。対象は「アクティビティ」の全サイズ（ランダム表示を含む）と「サーバー」の中・大です。複数人を表示しているときは、最初に終わる曲に合わせます。Bot接続時の通常の更新予定（約5分後）が先なら、そちらを優先します。

[実際の更新時刻はiOSが決める](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)ため、次の曲の表示が遅れることがあります。更新待ちの間、ほかに表示する情報がなければ、個人用ウィジェットは「前の曲」として曲名を残し、一覧はオンライン状態を表示します。

**右上の更新ボタン** を1回タップすると、設置した「アクティビティ」と「サーバー」の全ウィジェットに更新をリクエストします。サイズや表示する人が違っても、どのウィジェットからでもまとめて更新できます。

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
