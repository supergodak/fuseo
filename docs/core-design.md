# コア設計 — MaskingCore（WP-1成果物・確定版）

**版**: v1.0（2026-07-07・Fableで確定）／§4 だけ 2026-12-21 に現在の実装へ更新。**§2・§3・§5 は初版のまま**で、
在留カード（zairyu）・英語の項目（`*En`）・`analyze` の追加引数・`Input/` `Library/` `TextBox` などが未記載（更新は別途）。
**位置づけ**: WP-2以降（Opus 4.8）の実装はこの文書と `Sources/MaskingCore/{Model,Support,Pipeline}` の型定義に**従う**。
設計判断が必要になったら実装せず Fable にエスカレーション（設計書§0）。

---

## 1. 座標系規約（最重要・バグ源の封じ込め）

### 1.1 内部の唯一の座標系 = 「基準画像の正規化座標・左下原点」
- **基準画像（base image）** = 書類検出→台形補正→**正立化**まで済んだ CGImage。パイプライン後段（OCR・分類・
  ルール・候補・描画・書き出し）は全てこの画像を対象とする。
- 内部の矩形は全て `NormRect`（0..1 正規化・**左下原点**）。Vision の boundingBox・CIImage と同じ向きなので
  変換なしで受け渡せる。
- 変換が必要なのは次の2箇所**だけ**。必ず `CoordinateSpace` を通す（各所での手変換は禁止）:
  - 描画（CGContext・左下原点）: `CoordinateSpace.pixelRect(_:in:)` — 単純スケール
  - SwiftUI表示（左上原点）: `CoordinateSpace.viewRect(_:in:)` — Yフリップ＋スケール

### 1.2 プリセットJSONの固定領域は「上端基準 yTop」で書く（人間向け例外）
- WP-3 でオーバレイPNGを見ながら領域を測る人間（およびプレビュー系ツール）は**左上原点**で考えるため、
  JSON 上の固定領域だけは `{"x", "yTop", "w", "h"}`（左上原点・正規化）で記述する。
- ローダ（`MaskRule.Region.normRect`）が読み込み時に左下原点 `NormRect` へ変換する。**内部に yTop を持ち込まない**。
- 変換式: `y = 1 − yTop − h`（`CoordinateSpace.fromTopOrigin` に実装済み）。

### 1.3 正立化（WP-0知見の正式化）
- **Vision OCR は 180°逆さの文字を完全に読める**ため、認識可否では向きを判別できない。
- 向き決定は「正立スコア」= Σ(conf × 有意文字数)（対象は `upright == true` の観測のみ）で行う。
  `upright` はテキスト観測の四隅がテキスト自身の上下基準で付くことを利用し `topLeft.y > bottomLeft.y` で判定。
- **4方向（0/90/180/270°）すべてを正立スコアで比較**する（2026-07-08改定）。旧仕様の「縦長=横倒しカード
  とみなす2択」は縦長の紙書類（住民票等）を強制横倒しにするバグがあった。4方向比較なら縦書類は縦のまま勝つ。
  正立スコア全ゼロ時は総量スコアにフォールバック。コストはOCR×4（+0.3〜0.5s/枚・許容）。
- 自動が外れた場合の救済として `analyze(manualRotation:)`（時計回り90°×n・正立化結果へ追加適用・再OCR）。

---

## 2. データモデル（`Sources/MaskingCore/Model/` が正）

### 2.1 書類種別
```swift
enum DocumentType: String, Codable   // JSON の documentType と同じ raw value
// hokensho / shikakuKakuninsho / juminhyoMyNumber /
// menkyoshoFront / menkyoshoBack / myNumberCardFront / myNumberCardBack / generic
```
- PoC の `DocumentClass` は WP-2 で本型に置換して廃止する。
- `.generic` = 種別不明時のフォールバック（固定領域なし・動的検出＋手動マスクのみ）。
- `.myNumberCardBack` はプリセットの `warnings` に「この面は提出できない場面が多い（番号法）」を持つ。

### 2.2 プリセット（データ駆動・バンドルJSON）
```
Sources/MaskingCore/Resources/Presets/<documentType>.json   ※SPM resources: .process
```
スキーマ（v1）:
```json
{
  "schemaVersion": 1,
  "documentType": "menkyoshoFront",
  "displayName": "運転免許証（表）",
  "enhance": false,
  "classification": { "keywords": [ { "text": "運転免許証", "weight": 6 } ] },
  "warnings": [],
  "rules": [
    { "id": "menkyo.number", "label": "免許証番号",
      "kind": "dynamic", "detector": "licenseNumber12",
      "defaultOn": true, "padding": 0.012,
      "basis": "提出先により秘匿を求められる（自治体入札実務等）" },
    { "id": "menkyo.honseki", "label": "本籍（旧様式のみ）",
      "kind": "fixed", "region": { "x": 0.05, "yTop": 0.30, "w": 0.60, "h": 0.06 },
      "defaultOn": false,
      "basis": "取得制限情報（docomoローンFAQ等の提出実務）" }
  ]
}
```
規約:
- `id` は `<種別略称>.<欄名>` で一意。v2 の提出先テンプレートは `{ ruleStates: {"menkyo.number": true, ...} }`
  の**選択セット**としてこの id を参照する（前方互換の要）。
- `fallbackRegion`（dynamicルール専用・任意・yTop表記）: 検出子が0件のときに使う固定領域。
  規格で位置が固定の欄（マイナ裏の個人番号等）の「反射等でOCRが読めなくても位置で塗る」保険。
  候補ラベルに「（位置推定）」が付く。fixedルールに書くとバリデーションエラー
  （2026-07-07 dogfood起点。実測領域はクリーン/斜め両方の検出boxを包含して決める）。
- `basis`（根拠）は**全ルール必須**。確認UIにそのまま表示する。
- `enhance`: 基準画像に CIDocumentEnhancer を掛けるか。**カード類=false**（顔写真・地紋が破綻する）、
  紙書類（住民票等）=true。
- `padding`: マスク矩形の外周余白（正規化・既定 0.01）。「復元できない程度」の安全マージン。
- `kind: "fixed"` は `region`（yTop表記）必須、`kind: "dynamic"` は `detector` 必須。ローダがバリデーションする。

### 2.3 動的検出子
```swift
enum DetectorID: String, Codable
// myNumber12 / licenseNumber12 / creditCardLuhn / insurerNumber / kigoBango / face / qrBarcode
```
実装規約（WP-0知見の正式化）:
- **12桁系は「ちょうど12桁」のみ候補化**（窓スライド禁止）:
  A) 1観測内の極大数字連続（空白のみ除去後）が12桁 / B) 同一行（中心Y±2%）の数字のみ観測の合計が12桁。
  B は x昇順連結＋逆順の保険トライ（逆順不成立はログに残さない）。チェックデジットで確定する。
- 同一行判定は中心Y±2%に加えて**縦区間の重なり（低い方の文字高×35%以上）**でも成立
  （傾き残り対策・2026-07-07 dogfood）。比較は「行の末尾要素と」＝斜めの行を連鎖で追う。
- **ID-1アスペクト正規化（2パス）**: 斜め撮影では台形補正後の縦横比が実物からずれ OCR 精度が落ちる。
  種別が ID-1 確定カード（`DocumentType.isID1Card`）で長短比が 1.5858 から5%超ずれていたら、
  実物比へ再サンプルして OCR をやり直す（MaskingPipeline.analyze 内。正規化座標は水平スケール不変）。
- `insurerNumber` / `kigoBango`（保険証系）: 桁数（保険者番号=8桁または6桁）＋**近傍キーワード**
  （「保険者番号」「記号」「番号」が同一行または直上行にある）で判定。チェックデジットが無いため
  キーワード近接を必須条件にする（保険証実物のPoC測定後に閾値確定。未測定のまま実装だけ先行してよい）。
- `face`: VNDetectFaceRectanglesRequest。**既定OFF**のトグル用。
- `qrBarcode`: VNDetectBarcodesRequest（全シンボロジー）。

### 2.4 候補と確認フロー
```swift
struct MaskCandidate: Identifiable
// id: UUID / ruleID: String / label: String / box: NormRect（padding適用済み）
// source: .fixedRegion | .detector(DetectorID) / confidence: Float? / isOn: Bool（初期値=rule.defaultOn）
// basis: String
```
- 候補生成までがコア。**isOn の最終決定はユーザー**（確認UI必須・設計書§1.5）。
- 手動追加は `ManualMask`（矩形リスト＋ブラシストローク）。ブラシは点列＋線幅で持ち、描画時に不透明線として焼き込む。

---

## 3. パイプライン（`Sources/MaskingCore/Pipeline/Protocols.swift` が正）

```
URL ──DocumentRectifier──▶ PageImage（基準画像）
      PageImage ──TextRecognizer──▶ [OCRItem]
      ([OCRItem], presets) ──DocumentClassifier──▶ ClassificationResult
      (preset, PageImage, [OCRItem]) ──RuleEngine──▶ [MaskCandidate]
      （ユーザー確認: isOn編集＋ManualMask追加）
      (PageImage, 確定マスク) ──MaskRenderer──▶ CGImage（焼き込み済み）
      ([RenderedPage], ExportOptions) ──Exporter──▶ 出力ファイル
```
- 各段は protocol。標準実装は `Vision`/`CoreImage` 版（WP-2）。テストはフィクスチャ実装を差し込む。
- オーケストレータ `MaskingPipeline.analyze(url:) -> AnalyzedPage` が rectify→ocr→classify→candidates を一括実行。
  `AnalyzedPage` = PageImage＋OCR＋分類＋候補のスナップショット（UIはこれを表示・編集する）。
- **エラー方針**: 書類検出失敗は throw せず「全面フォールバック＋ `rectified=false`」で続行（PoC実証済み）。
  読み込み不能・OCR実行失敗のみ `MaskingError` を throw。

## 4. Render / Export 契約（WP-4実装・2026-12-21 に現在の実装へ更新）

- `MaskRenderer.burnIn(page:texts:masks:strokes:)`: 新規ビットマップに基準画像を描き、確定マスクを**完全不透明**で塗る
  （黒 #000 固定）。α合成・注釈・レイヤーは禁止。出力は新しい CGImage（元ピクセルはマスク下に存在しない）。
  - 焼き込み順は **基準画像 → 文字（文字入れ 0.3.0）→ 矩形マスク → ブラシ**。マスクは常に文字の上。
  - ブラシは丸キャップの線。太さ（ピクセル）は `BrushStroke.pixelLineWidth(in:)`＝`max(1, width × 画像の短辺)`。
- `RenderedPage { image, ocrItems, maskRects, maskStrokes }`: Exporter への入力。
  - **アプリの書き出しは必ず `RenderedPage.burnedIn(_:renderer:)` で作る**。焼き込みに使った矩形とブラシを、
    テキスト層の除外用にそのまま持たせるため（別々に渡すと片方を渡し忘れる。下の 2026-12-21 の不具合）。
- `Exporter`:
  - JPEG/PNG: `CGImageDestination` を**メタデータ辞書なし**で生成（EXIF・GPS・サムネイルを引き継がない）。
  - PDF: 焼き込み済みラスタのみを埋め込む。検索可能PDFのテキスト層は、**塗った範囲（矩形・ブラシ）に
    少しでもかかる OCRItem を丸ごと除外**して合成する（マスク下の文字列をPDFに残さない）。
    判定は `RenderedPage.isMasked(_:)` の 1 か所。ブラシはピクセル座標で、線の中心から
    `太さ/2 + 1px` 以内に OCRItem の枠があれば「かかる」とする（`BrushStroke.intersects(_:imageSize:)`）。
    一部だけかかった行も丸ごと外す（安全側。塗っていない残りの文字は検索できなくなる）。
  - PDF の文書情報（作成ソフト・日時）は `PDFInfoScrubber` で書き換える。失敗してもログだけで書き出しは続く
    （形は `PDFOutputInfoTests` が見張る）。
  - カラーモード → 透かしの順に、焼き込み済み画像へ適用する（マスクの黒は変わらない。透かしはマスクの上にも重なる）。
  - テスト: 出力のメタデータ走査・PDFテキスト層走査（矩形＝`RenderExportTests`、ブラシ＝`BrushTextLayerTests`）・
    マスク領域ピクセル検証。
- `ExportOptions { format: .pdf | .jpeg | .png, searchableText, jpegQuality, colorMode: .color | .grayscale | .blackWhite,
  watermark: Watermark?, maxBytes: Int?, pdfPassword: String? }`
  - 提出用の設定（Mac 0.4.0・iOS 1.3.0）: 透かし／ファイルの大きさの上限／PDF のパスワード（半角 32 字まで・コアで検証）。
    透かしの文言とパスワードはアプリが保存しない（アプリ層の決まり）。

### 4.1 不具合の記録（2026-12-21・設計書との突き合わせで発見）
- 内容: ブラシで塗った下の文字が、検索可能PDFのテキスト層に残っていた（Mac・iOS。画素は黒く塗られている）。
- 原因: テキスト層の除外が `maskRects`（ON の候補＋手動矩形）だけを見ていて、ブラシを渡していなかった。
- 対応: 上の `maskStrokes`・`isMasked`・`burnedIn`。再現は `BrushTextLayerTests`（実際の文字認識で読んだ行を塗って PDF の文字を取り出す）。

## 5. ファイル配置と作業指示

```
Sources/MaskingCore/
  Model/        DocumentType.swift / Preset.swift / Candidate.swift     ← WP-1で確定済（変更はFable承認制）
  Support/      CoordinateSpace.swift                                    ← 同上
  Pipeline/     Protocols.swift                                          ← 同上
                VisionRectifier.swift / TextRecognition.swift /
                Classifier.swift / RuleEngine.swift / MaskingPipeline.swift   ← WP-2（PoCPipelineから移植・製品化）
  Render/       MaskRenderer.swift / Exporter.swift                      ← WP-4（Fable）
  Resources/Presets/*.json                                               ← WP-3（Opus）
  PoC.swift 等（PoCPipeline/Checkdigits/Overlay）                        ← WP-2完了時にPoCPipelineを廃止、
                                                                            Checkdigits/OverlayはPipeline/Testsへ吸収
Sources/poc/    測定CLI。WP-2完了後は MaskingPipeline を叩く回帰テストとして維持
```

### Opus への具体指示（WP-2/3で従うこと）
1. 型・スキーマ・座標規約は本書と Model/Support/Protocols のとおり。**変えたくなったら中断して Fable へ**。
2. PoCPipeline のロジック（正立スコア・ちょうど12桁・行グルーピング±2%）は**そのまま移植**する。挙動を変えない。
3. プリセットJSONの固定領域は `fixtures-private/out/*-overlay.png` を画像ビューアで開き、左上原点の比率で
   `yTop` 表記のまま記入する（内部変換はローダがやる。自分で 1−y−h 計算をしない）。
4. 実物写真（fixtures-private/）は**コミット禁止**。テストフィクスチャが要る場合は合成画像を生成する。
5. 各実装完了時に `swift run poc fixtures-private/*.jpeg` を回し、WP-0結果（docs/poc-results.md のサマリ表）から
   後退していないことを確認する。
