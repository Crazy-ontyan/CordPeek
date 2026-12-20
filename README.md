# CordPeek

iOS 17以降のiPhone向けの個人用WidgetKitアプリです。日本語・英語・自動切り替えに対応します。ウィジェット編集画面の項目名はiOSの言語に従います。

## タブの動き

[60fpsの操作動画](CordPeek-LiquidGlass.mp4) と [タップ・ドラッグできる見本](CordPeek-App.html) はブラウザ版です。iOS 26以降はシステムのLiquid Glassタブバー、iOS 17・18は標準マテリアルとばねの動きによる互換表示です。iOS版のアニメーション速度はシステム設定などで変わります。

## アプリの使い方

[オフラインの操作見本](CordPeek-App.html)で4タブや言語の切り替えを確認できます。通信やIDの登録はアプリ本体で行います。

- ホームの＋でお気に入りを4人まで保存します。下に引いて更新できます。
- サーバーの＋で2件まで登録できます。公開情報から通話中のチャンネルを優先して最大8件、参加者は各5人まで表示します。
- ウィジェットで種類とサイズを選び、IDをコピーします。ホーム画面へはiOSのウィジェット追加操作を使います。
- 設定で日英・自動、アクセントカラー、取得先を変更できます。ライト・ダークはiPhoneの設定に従います。

### 自分のBot用APIを使う場合

初期値はLanyardです。別の取得先には自分で管理するHTTPSのベースURLを入力します。保存時と起動・更新時に登録済みIDを送信します。例えば https://example.org/v1/users を指定すると GET /v1/users/{ID} を呼び出します。認証ヘッダーを付けない仕様です。個人用データを公開せず、アクセス制御されたプライベートネットワークで運用してください。Botトークンはサーバー内で保管してください。サーバープログラムはこのパッケージに含まれません。

応答形式は [Lanyard](https://github.com/Phineas/lanyard) と同じです。data に discord_user（id と username）、discord_status、activities、listening_to_spotify、任意の spotify を返します。時刻はミリ秒です。IDの一致を確認します。ウィジェットにもIDを登録する前に「自分のAPIのURL」を指定してください。空欄のままだとLanyardを使用します。

## GitHub Actions で未署名IPAを作る

1. [CordPeekのBuild IPA](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/ipa.yml) を開きます。main にアプリ、ウィジェット、テスト、ビルド設定の変更をプッシュすると自動で実行します。
2. 手動で作るときは Run workflow から main を選択します。署名用の証明書やDiscordの認証情報は不要です。リポジトリに個人のIDやトークンを追加しないでください。
3. 成功した実行の Artifacts から CordPeek をダウンロードし、ZIPを展開します。
4. CordPeek.ipa をiPhoneの「ファイル」へ保存します。SideStoreの My Apps で ＋ を押して選び、拡張機能の削除を尋ねられたら保持します。アプリ本体とウィジェット拡張の2つのApp IDを使用します。
5. アプリを一度起動してプレビューを確認します。ホーム画面の編集から CordPeek を追加し、長押し →「ウィジェットを編集」でIDや言語を指定します。プレビューの保存値はウィジェットと独立しています。

Macで作る場合はXcode 26以降とXcodeGenをインストールして bash build.sh を実行します。出力は build/CordPeek.ipa です。

## 表示内容

- Activity（小・中）では本人が[Lanyard](https://github.com/Phineas/lanyard)で公開しているDiscordユーザーIDを指定します。標準の取得先はapi.lanyard.restです。Lanyardに参加すると他の人もその情報を取得できます。空欄ではサンプルだけを表示します。自分のDiscordトークンやBotトークンは不要です。
- Activity（大）では最大4人のゲーム・経過時間・Spotifyを同時に確認できます。ホームでIDをカンマか改行で区切って保存し、「ウィジェット」→「アクティビティ」→「大」を選びます。IDをコピーし、ホーム画面でCordPeekの「アクティビティ」大サイズを追加して「ウィジェットを編集」のDiscord ID欄に貼り付けます。先頭から重複を除いた4人までを表示し、小・中サイズは先頭1人だけを使います。全員分が空欄なら見本になります。取得できなかった人は入力順の番号と理由を表示します。
- ゲームの開始時刻がある場合は経過時間を表示します。Spotifyはジャケット、曲名、アーティスト、進捗を表示します。終了時刻に表示を切り替える予定を登録します。更新を15分後に要求しますが、iOSが実際の時刻を決めます。曲の変更やゲーム終了がすぐに反映されない場合があります。アプリのホームを下に引くと最新情報を再取得できます。
- ゲーム名の横に[Discordのアクティビティ画像](https://docs.discord.com/developers/events/gateway-events#activity-object-activity-assets)を表示します。内容はゲームが指定するため、マップなどの場合もあります。ゲーム画像はDiscordのCDNまたはメディアプロキシ、ジャケットはLanyardが返すSpotifyの画像URL（i.scdn.co）から読み込みます。画像が取得できない場合は汎用アイコンになります。空欄の見本と Preview.html では同梱したサンプル画像を使います。
- Servers（小）はバナーまたは2件のサーバーを表示します。タップ先は1件目です。ロゴはサーバー名の先頭文字です。バナーはアプリ独自の背景です。
- Servers（中）は指定した通話チャンネルに公開中の参加者がいればその部屋を、いなければ公開中で最も人数の多い通話を表示します。タップでDiscordのリンクを開きます。通話には自動参加しません。
- Servers（大）は公開メンバーを名前順に最大5人表示します。名前の部分一致で絞り込めます。ゲーム名が公開データに含まれる場合だけ表示します。
- Servers はサーバーIDか https://discord.com/channels/サーバーID/チャンネルID を指定します。公開ウィジェットが無効の場合は「ショートカットのみ」を使えます。公開化するとサーバー外からも情報を閲覧できるため管理者と確認してください。Discordが返すメンバーは最大100件で、通話人数も取得範囲に限られます。アバターはDiscord CDNから読み込みます。
- Inbox（大）は表示見本です。メッセージ取得・既読操作はありません。

## 検証

build.sh は macOS で Tests/Check.swift を実行し、iOS実機向けビルド、拡張の同梱、IPAのZIP検査を行います。インストール後は空欄の見本、日英の切替、ID不正時のエラー、実サーバーでの取得、ウィジェットのタップ先を確認してください。SideStoreで設定共有に依存しないようApp Groupsを使っていません。

[Discord公開ウィジェット仕様](https://docs.discord.com/developers/resources/guild#guild-widget-object) · [Appleの更新仕様](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date) · [SideStoreの設定共有についての報告](https://github.com/SideStore/SideStore/issues/1437)
