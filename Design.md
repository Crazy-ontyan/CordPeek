# CordPeek の画面設計

iPhoneでの起動後すぐにお気に入りの人のゲームと曲を読めることを優先した。以前はID入力、サイズ、言語が同じフォームに並び、確認するたびに設定を経由していた。今回は閲覧と編集を分離した。4つの移動先を常時表示し、入力は＋から開くシートにまとめた。

## READMEの画像を更新する

[Native iPhone previews](https://github.com/Crazy-ontyan/CordPeek/actions/workflows/previews.yml) を手動で実行すると、iPhone 17 Pro（iOS 26.2）のシミュレータで日本語版と英語版の見本を撮影する。撮影に使うコードはビルド時に一時コピーにだけ追加する。アプリとウィジェットの配布ターゲットには含めない。

1. 成果物の `CordPeek-native-previews` を展開する。
2. ホーム、サーバー、ウィジェット、設定、ライトモードの画像を確認して `docs/screens/` に置く。通知や個人情報が写っていないことも確認する。
3. `cover-ja.png`、`cover-en.png`、`channels-ja.png`、`channels-en.png` は `docs/` に置く。これは [WidgetBoard.swift](Tools/Previews/WidgetBoard.swift) がウィジェット用のSwiftUIビューを並べた見本で、iOSのホーム画面を撮影したものではない。再生バーの描画と文字の見切れを確認する。

リポジトリ直下のHTML、PNG、MP4は初期のブラウザ版デザイン資料。READMEにはシミュレータで生成した画像を使う。

## 配置

狭い画面は縦スクロールにして、横に収まらないアバターだけを横スクロールする。広い画面もiPhone用の4タブを維持する。ゲームと曲を同じ人の下にまとめ、名前が重複する見出しを省いた。

```
Compact                     Regular
CordPeek            +       CordPeek                         +
Favorites                   Favorites
(o) (o) (o) (o) ...         (o)     (o)     (o)     (o)
Activity                    Activity
(o) Sora     Online         (o) Sora                    Online
  Game        40:50            Game   Survival           40:50
  Song / Artist                Song   Artist
Home Servers Widgets Prefs  Home   Servers   Widgets   Settings
```

## 参考にした設計指針

[dickwu/apple-design-skill](https://github.com/dickwu/apple-design-skill/tree/eb3fb3a0dccdd957c53a48a28c258cd9163d942b) の references/hig に従った。以下は適用内容の要約。

- tab-bars.md › Best practices — ラベル付きのTabViewは主要画面の移動に使い、追加操作は各画面内に置く。
- layout.md › Visual hierarchy、sheets.md › Best practices — 主な情報を先に表示し、編集には保存とキャンセルを用意する。
- typography.md › Conveying hierarchy、accessibility.md › Vision — 本体ではLarge Title、Headline、Subheadline、Footnoteを使う。ステータスは色に加えて文字や形で区別する。
- branding.md › Best practices、dark-mode.md › Best practices — 操作は標準部品を使い、外観は端末に追従する。

青紫のアクセント、動物のアバター、夜の山並み、吹き出しから目がのぞくマークはCordPeek用のデザイン。プレビューは独自のSVGアイコン、本体はSF Symbolsを使用。不要な起動アニメーションを省いた。

## 配色と検査

以下は独自の配色で、比率はスキルの contrast.mjs でHTMLの既定テーマから算出した値。

| 組み合わせ | ライト | ダーク |
| --- | --- | --- |
| 本文 / 全体背景 | #191A22 / #F1F2F7  15.50:1 | #F6F6FA / #18191E  16.28:1 |
| 補足 / 行背景 | #535665 / #FFFFFF  7.27:1 | #B5B8C7 / #25262E  7.63:1 |
| 補足 / 全体背景 | 6.51:1 | 8.90:1 |
| 入力ヒント / 入力欄 | 5.96:1 | 8.18:1 |
| 白 / 主要ボタン | #FFFFFF / #5554DC  5.69:1 | 同左 |
| アクセント / 薄い塗り | 6.70:1 | 7.10:1 |
| アクセント / 行背景 | #4745BD / #FFFFFF  7.36:1 | #ADB5FF / #25262E  7.76:1 |

ブラウザで幅320・390・1080px、ライトとダーク、日英切替、タブ、サイズ選択、ダイアログを確認した。HTMLは端末内で完結する見本。iOS版の外観、VoiceOver、最大文字サイズ、実際の通信と署名はXcodeと実機での確認が必要。

## タブの切り替え

約1.3秒と4.2秒の参考動作に合わせ、ページは即時に置き換え、選択中の領域だけを動かす。iOS 26以降は [SwiftUIのTabView](https://developer.apple.com/videos/play/wwdc2025/102/?id=210) にガラスとタッチ追従を任せる。スクロールしても4つの移動先が残るよう tabBarMinimizeBehavior(.never) を指定する。iOS 17・18は regularMaterial と matchedGeometryEffect で補う。選択中のタブのみ色を変え、スクロール位置を保持する。

apple-design の liquid-glass.md › The two layers と motion.md › Providing feedback に沿って、ガラスをナビゲーションに限定した。ブラウザ版の選択表示は355msで伸縮して収束する。背景のぼかしと動きは軽減設定に対応する。実機のガラス表現や移動時間はOSに依存する。

## iPhoneでの書体とアイコン

アプリ本体とウィジェットのテキストは Shared/Typography.swift でiOSシステムフォントに日本語用のヒラギノ角ゴシックを指定する。英数字はSF Pro。標準タブバーやナビゲーションの書体はiOSが管理する。操作アイコンにはSF Symbolsを使用する。アプリのロゴ、個人画像、ゲーム・楽曲のアートは個別の画像を使う。FigmaとHTMLの見本のフォントやアイコンは実機と異なる。
