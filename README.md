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

<sub>Build 22のSwiftUIプレビューです。Soraだけに見本のプロフィールバナーを設定しています。</sub>

</div>

## できること

| ウィジェット | サイズ | 表示内容 |
| --- | --- | --- |
| アクティビティ | 小・中 | 1人のゲーム、経過時間、曲名とジャケット。お気に入りのランダム表示にも対応 |
| アクティビティ | 大 | 名前で選んだ最大4人。1人につきゲーム、音楽、ステータスの順に最大2件 |
| アクティビティ | ロック画面 | 長方形、行内、円形でお気に入りを表示 |
| サーバー | 小・中・大 | 小はオンライン人数とバナー、または2件のサーバー。中・大はメンバー一覧 |
| 通話 | 小・中・大 | 全VCの参加者一覧、または名前で選んだVCの参加者 |
| 受信箱 | 小・中・大 | 最新の未読を1件・2件・3件表示。全サイズで個別既読と一括既読に対応 |

音楽だけを再生中のときは、ジャケットを大きく表示し、曲名とアーティスト名を別の行に配置します。再生の開始・終了時刻が届くと、再生バーに経過時間と曲の長さを添えます。大サイズで1人を選ぶとジャケットが中央に表示されます。ゲームも起動中なら、ゲームと曲を上下に並べます。

メンバー一覧ではオンライン（退席中・取り込み中を含む）を優先し、同じ区分では★を先に表示します。長い名前や曲名は末尾を省略します。サーバーの中・大ではゲーム、音楽、オンライン状態の順に1件を選び、カスタムステータスは表示しません。

アバターデコレーション、ネームプレート、プロフィールバナーは静止画で表示します。サーバー専用のプロフィールを優先し、バナーがなければ単色です。通常のプロフィールバナーはBotが5分間キャッシュします。

<img src="docs/channels-ja.png" width="100%" alt="受信箱、通話、アクティビティの表示例です。投稿とユーザーは架空です。">

<sub>受信箱、通話、アクティビティの表示例です。投稿とユーザーは架空です。</sub>

## アプリの画面

<p align="center">
  <a href="docs/screens/home-ja.png"><img src="docs/screens/home-ja.png" width="23%" alt="ホーム"></a>
  <a href="docs/screens/servers-ja.png"><img src="docs/screens/servers-ja.png" width="23%" alt="サーバー"></a>
  <a href="docs/screens/widgets-ja.png"><img src="docs/screens/widgets-ja.png" width="23%" alt="ウィジェット"></a>
  <a href="docs/screens/settings-ja.png"><img src="docs/screens/settings-ja.png" width="23%" alt="設定"></a>
</p>

Build 22の見本データをiPhone 17 Pro（iOS 26.2）のシミュレータで撮影しました。画像を選ぶと拡大できます。ライトモードの [ホーム](docs/screens/light-ja.png) と [サーバー](docs/screens/servers-light-ja.png) も確認できます。

<a id="download"></a>

## IPAの入手とインストール

**iOS 17以降のiPhone** に対応しています。配布IPAにはApp Groupsの指定を残すための仮署名が付いています。インストール時にご自身のAppleアカウントで再署名します。

**[v0.13.0 · Build 31 の実行結果](https://github.com/Crazy-ontyan/CordPeek/actions/runs/51343881164)** · [SHA-256](docs/build-31.sha256) · [対応するソース](https://github.com/Crazy-ontyan/CordPeek/tree/ca5c8cbc8d1876ceefcd2d9430f8b67a7e13a25b)

1. GitHubにログインし、実行結果の **Artifacts → CordPeek** からZIPをダウンロードします。保存期限が切れていたら、[Build IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) で緑のチェックが付いた新しいビルドを選ぶか、[ソースからビルド](#build)してください。
2. ZIPを展開し、`CordPeek.ipa` をiPhoneの「ファイル」に保存します。上のSHA-256は **Build 31の展開後のIPA** 用です。
3. [SideStore](https://sidestore.io/) の **My Apps → ＋** でIPAを選びます。拡張機能を削除するか聞かれたら、**保持**してください。削除するとウィジェットが使えません。

Build 31はGitHub Actionsでビルドとウィジェットの同梱を検証済みです。実機での動作は未確認です。

<a id="setup"></a>

## 最初の設定

| 目的 | 設定する場所 | 入力するもの |
| --- | --- | --- |
| メンバー、通話、投稿を見る | 設定 → サーバーを追加 | 管理者から受け取った登録用URLまたはBotのHTTPS URL |
| 公開サーバーの人数や通話を見る | 設定 → サーバーを追加 | 公開ウィジェットが有効なDiscordのチャンネルリンク |
| Lanyardの公開アクティビティを見る | 設定 → LanyardのユーザーIDを管理 | [Lanyard](https://github.com/Phineas/lanyard) で公開している人のDiscordユーザーID |

同じBotが複数のサーバーに参加していて、管理者が自動検出を有効にしていれば、**1つのURLで複数のサーバー**を登録できます。2件目からは **設定 → サーバーを追加 → 登録済みのBotから追加** で、登録済みのサーバー名をタップし、追加先を選びます。お気に入りと本人確認はサーバーごとに管理します。

「サーバーを管理」で名前や絞り込みを編集し、並べ替えや削除ができます。登録用URLは信頼できる管理者から直接受け取り、第三者には渡さないでください。Discordのトークンは入力しません。自分で運用する場合は [Botのセットアップ](Bot/README.md) を参照してください。

「サーバー」で接続先を選び、名前の横の★をタップすると、そのサーバーのお気に入りに追加されます。「ホーム」で取得先を切り替えると、別サーバーやLanyardのお気に入りも表示できます。公開サーバーの匿名メンバーには★を付けられません。

「ウィジェット」タブの「既定のサーバー」はサーバータブと、接続先を固定していないサーバー・通話ウィジェットに反映されます。ホームの取得先は別に選べます。

### ウィジェットを追加する

1. ホーム画面を長押しし、ウィジェット一覧から **CordPeek** を選びます。ロック画面ではカスタマイズ画面で「アクティビティ」を選びます。
2. 長押しして **ウィジェットを編集** を開きます。登録済みのサーバーや取得先を名前で検索して選ぶと、アプリで接続先を切り替えてもウィジェットを固定できます。
3. 「アクティビティ」の小・中は表示する人を選ぶか「お気に入りをランダム表示」をオンにします。大は「個別に選ぶ」で最大4人を指定できます。
4. 「通話」は **サーバー → ボイスチャンネル** の順に選びます。名前で検索して1つに固定するか、「すべてのVC」で一覧に戻せます。同名のVCにはIDの末尾が表示されます。以前に入力したIDは、新しい選択をするまで有効です。
5. 「背景色」で6色から選択します。バナー、画像、経過時間、再生バー、更新からの時間など、種類に応じて表示項目を切り替えられます。

**ランダム表示**はゲーム、音楽、その他の活動（配信や視聴など）の順に一巡し、同じ優先度の中で順番をシャッフルします。活動中の人がいないときはオンラインの人（退席中・取り込み中を含む）、全員がオフラインのときは全員が候補です。カスタムステータスだけでは優先されません。

「設定 → 非表示にするアプリ」でDiscord上のアプリ名を改行かカンマで区切ると、ホームとウィジェットで非表示になります。曲をタップするとSpotify、Apple Music、YouTube Musicで開けます。Spotifyの曲IDがない場合などは曲名とアーティスト名を検索します。アプリと各ウィジェットで開くサービスを選べます。

### 受信箱と鍵付き通話

1. 登録したサーバーのDiscordで `/cordpeek` を実行します。自分だけに表示されたコードをコピーします。有効期間は10分間で、1回だけ使えます。第三者には渡さないでください。
2. CordPeekで **設定 → 受信箱 → サーバー名 → 本人確認** を開き、コードを貼り付けて「この端末を連携」をタップします。サーバーごとに1回の操作で、受信箱と通話の両方に反映されます。再連携すると同じユーザーの以前の端末は解除されます。解除だけを行う場合はDiscordで `/cordpeek` の `unlink` をTrueにします。
3. 受信したいチャンネルを検索して選び、「保存」を押します。「すべて選択」は現在の一覧に適用されます。「自分へのメンションのみ」は直接のユーザーメンションが対象です。

連携前は全員向けのチャンネルだけが表示されます。連携後は次の範囲で利用できます。

- **受信箱**では、本人とBotが閲覧・履歴参照できるテキスト、お知らせ、通話内チャット、進行中のスレッド（フォーラム投稿を含む）の最新30件をチャンネルごとに取得します。非公開スレッドは参加状況や管理権限も確認します。管理者の許可リスト外、年齢制限付き、アーカイブ済み、DMは対象外です。
- **通話**には本人とBotが見られる鍵付きVCも表示されます。参加権限は変わりません。通話の参加者を見るために受信箱のチャンネルをオンにする必要はありません。
- **投稿のタップ**で同じチャンネルのその投稿までを、この端末のCordPeek内で既読にしてDiscordで開きます。公式アプリの既読とは同期しません。
- **投稿横の白いチェック**はその投稿だけを既読にします。**上部のミント色のチェック**は、ウィジェットの対象チャンネルごとに、取得済みの最新投稿までを一括で既読にします。画面外の投稿も対象です。サーバーを固定した場合はそのサーバーだけに適用されます。
- 小は最新の未読1件、中は2件、大は3件を表示します。本文はウィジェットの編集で隠せます。権限変更前の表示が次の更新まで残る場合があります。

<a id="privacy"></a>

## データの扱いと更新

選んだ接続先にサーバーID、ユーザーID、対象チャンネルIDが送信されます。既読管理には投稿IDを使います。既読操作を素早く反映するため、受信箱の投稿を端末内の保護されたキャッシュに保存し、取得から5分以内の一覧を再利用します。更新ボタンを押すと新しく取得します。ウィジェットやロック画面は周囲からも見えるため、表示内容を確認してください。登録用URLの招待コードは初回認証だけに使い、認証情報は共有キーチェーンに保存します。画像はDiscordや音楽サービスから読み込みます。曲を開くと選択したサービスに曲IDや検索語が送られます。

Discordから共有された情報だけを表示します。フレンド限定のアクティビティなどは表示されないことがあります。[Discordの共有設定](https://support.discord.com/hc/ja/articles/7931156448919)も確認してください。

- 更新ボタンとショートカットの「CordPeekのウィジェットを更新」は、アクティビティ・サーバー・通話・受信箱をまとめて更新します。オートメーションで「アプリが閉じられたとき」にも実行できます。
- 音楽の終了時刻が届いた場合は、曲が終わった約3秒後を目安に再取得をリクエストします。ランダム表示は約5分ごとに切り替わるよう設定しています。[実際の更新時刻はiOSが決めます](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)。
- アプリを開いている間はBotの変更を受信します。受信箱は表示中に約1分間隔で更新し、下に引いて手動でも更新できます。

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
