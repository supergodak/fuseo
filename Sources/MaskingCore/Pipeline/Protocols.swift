import Foundation
import CoreGraphics

// パイプライン各段の I/O 型と protocol（core-design.md §3 が正）。
// 標準実装は Vision/CoreImage 版（WP-2）。テストはフィクスチャ実装を差し込む。

// MARK: - I/O 型

/// 基準画像＝書類検出→台形補正→正立化済みの画像。後段はすべてこれを対象にする。
public struct PageImage {
    public let cgImage: CGImage
    public let pixelSize: CGSize
    /// 原本ファイル参照（出力には含めない。セッション終了時に破棄可能）
    public let sourceURL: URL?
    /// 書類検出に成功したか（false = 全面フォールバック。エラーにはしない）
    public let rectified: Bool
    public let quadConfidence: Float?

    public init(cgImage: CGImage, sourceURL: URL?, rectified: Bool, quadConfidence: Float?) {
        self.cgImage = cgImage
        self.pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        self.sourceURL = sourceURL
        self.rectified = rectified
        self.quadConfidence = quadConfidence
    }
}

public struct ClassificationResult: Sendable {
    public let type: DocumentType
    public let score: Int
    /// スコア降順の全順位（診断・確認UIの「種別を変更」候補に使う）
    public let ranking: [(type: DocumentType, score: Int)]

    public init(type: DocumentType, score: Int, ranking: [(type: DocumentType, score: Int)]) {
        self.type = type
        self.score = score
        self.ranking = ranking
    }
}

/// 動的検出子の出力。RuleEngine が MaskCandidate へ変換する（padding適用はその時点）。
public struct DetectedField: Sendable {
    public let detector: DetectorID
    public let box: NormRect
    public let confidence: Float?
    /// ログ・確認UI表示用の部分マスク済み説明（例: "31********37"）。生の番号は保持しない。
    public let maskedDescription: String?

    public init(detector: DetectorID, box: NormRect, confidence: Float?, maskedDescription: String?) {
        self.detector = detector
        self.box = box
        self.confidence = confidence
        self.maskedDescription = maskedDescription
    }
}

/// analyze() の結果スナップショット。確認UIはこれを表示・編集する。
public struct AnalyzedPage {
    public let page: PageImage
    public let ocr: [OCRItem]
    public let classification: ClassificationResult
    public let preset: DocumentPreset
    public var candidates: [MaskCandidate]
    public var manual: ManualMask
    /// 文字入れ（0.3.0）の文字枠。マスクではない（マスク数・ゼロマスク判定に数えない）。焼き込みはマスクより先。
    public var texts: [TextBox]

    public init(page: PageImage, ocr: [OCRItem], classification: ClassificationResult,
                preset: DocumentPreset, candidates: [MaskCandidate], manual: ManualMask = ManualMask(),
                texts: [TextBox] = []) {
        self.page = page
        self.ocr = ocr
        self.classification = classification
        self.preset = preset
        self.candidates = candidates
        self.manual = manual
        self.texts = texts
    }

    /// 焼き込み対象の最終マスク矩形（isOn の候補＋手動矩形。ブラシは renderer が別途扱う）。
    public var effectiveMaskRects: [NormRect] {
        candidates.filter(\.isOn).map(\.box) + manual.rects
    }
}

/// Exporter への入力（検索可能PDFのテキスト層からマスク下の文字を除外するため OCR とマスクを併せて渡す）。
public struct RenderedPage {
    public let image: CGImage            // 焼き込み済み
    public let ocrItems: [OCRItem]       // 基準画像のOCR（テキスト層合成用）
    public let maskRects: [NormRect]     // 適用済みマスク（交差する OCRItem をテキスト層から除外）
    public let maskStrokes: [BrushStroke] // 適用済みブラシ（かかった OCRItem をテキスト層から除外）

    public init(image: CGImage, ocrItems: [OCRItem], maskRects: [NormRect], maskStrokes: [BrushStroke] = []) {
        self.image = image
        self.ocrItems = ocrItems
        self.maskRects = maskRects
        self.maskStrokes = maskStrokes
    }

    /// 確定済みページを焼き込み、テキスト層の除外に要る情報（矩形・ブラシ）を漏れなく付けて返す。
    /// アプリの書き出しは必ずこれを通す（焼き込んだマスクとテキスト層の除外がずれないように）。
    public static func burnedIn(_ page: AnalyzedPage, renderer: MaskRendering) throws -> RenderedPage {
        let masks = page.effectiveMaskRects
        let image = try renderer.burnIn(page: page.page, texts: page.texts, masks: masks, strokes: page.manual.strokes)
        return RenderedPage(image: image, ocrItems: page.ocr, maskRects: masks, maskStrokes: page.manual.strokes)
    }

    /// この OCR 観測が、塗った範囲（矩形・ブラシ）に少しでもかかるか。かかるものはテキスト層に入れない。
    public func isMasked(_ item: OCRItem) -> Bool {
        if maskRects.contains(where: { $0.intersects(item.box) }) { return true }
        let size = CGSize(width: image.width, height: image.height)
        return maskStrokes.contains { $0.intersects(item.box, imageSize: size) }
    }
}

public struct ExportOptions: Sendable {
    public enum Format: String, Sendable { case pdf, jpeg, png }
    /// 出力のカラーモード（v1.1 スキャンユーティリティ）。**焼き込み後**に適用するため
    /// マスクの黒は常に黒のまま＝墨消しの正しさに影響しない。
    public enum ColorMode: String, Sendable, CaseIterable {
        case color        // 元のまま
        case grayscale    // グレースケール（彩度0）
        case blackWhite   // 白黒二値（Otsu自動しきい値・文書向け）
    }
    public var format: Format
    public var searchableText: Bool      // pdf のみ有効
    public var jpegQuality: Double
    public var colorMode: ColorMode
    /// 透かし（0.4.0）。nil か文言が空なら入れない。カラーモードの**後**に焼き込む（白黒でも消えない）。
    public var watermark: Watermark?
    /// ファイルの大きさの上限（バイト・0.4.0）。PDF と JPEG で有効（JPEG/PNG を複数ページで書くときは 1 ファイルごと）。
    /// 収まるまで JPEG の画質と解像度を段階的に下げる。下限まで下げても収まらなければ `sizeLimitUnreachable`。
    public var maxBytes: Int?
    /// PDF を開くときのパスワード（0.4.0・PDF のみ）。nil か空ならかけない。保存はしない（呼び出し側の責務）。
    public var pdfPassword: String?

    public init(format: Format, searchableText: Bool = false, jpegQuality: Double = 0.9,
                colorMode: ColorMode = .color, watermark: Watermark? = nil,
                maxBytes: Int? = nil, pdfPassword: String? = nil) {
        self.format = format
        self.searchableText = searchableText
        self.jpegQuality = jpegQuality
        self.colorMode = colorMode
        self.watermark = watermark
        self.maxBytes = maxBytes
        self.pdfPassword = pdfPassword
    }

    /// 実際にかけるパスワード（PDF で、空でないときだけ）。
    public var effectivePDFPassword: String? {
        guard format == .pdf, let p = pdfPassword, !p.isEmpty else { return nil }
        return p
    }

    /// パスワードに使える長さの上限（AES-128 の PDF は 32 バイトより後ろを読まないため）。
    public static let pdfPasswordMaxLength = 32

    /// パスワードに使えるか: **半角の英数字と記号（空白を含む ASCII の印字文字）だけ・32 文字まで**。
    /// macOS は ASCII 以外のパスワードで PDF を作れず、作れる他の実装の PDF も、プレビュー（PDFKit）は
    /// ASCII 以外のパスワードで開けない（2026-11-16 実測）。相手が開けない PDF を作らないための制限。Windows 版も同じ。
    public static func isValidPDFPassword(_ password: String) -> Bool {
        !password.isEmpty && password.count <= pdfPasswordMaxLength
            && password.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value <= 0x7E }
    }
}

/// バイト数の表示（「2 MB」など。1 MB = 1,000,000 バイト＝申込みフォームの上限の書き方に合わせる）。
public enum ByteSize {
    public static func label(_ bytes: Int) -> String {
        if bytes >= 1_000_000 {
            let mb = Double(bytes) / 1_000_000
            return mb >= 10 || mb == mb.rounded() ? "\(Int(mb.rounded())) MB" : String(format: "%.1f MB", mb)
        }
        return "\(max(1, Int((Double(bytes) / 1000).rounded()))) KB"
    }
}

public enum MaskingError: Error, CustomStringConvertible {
    case loadFailed(String)
    case renderFailed
    case presetInvalid(String)
    case exportFailed(String)
    /// ファイルの大きさの上限に収められない（0.4.0）。`smallestBytes` は下限まで下げたときの大きさ。
    case sizeLimitUnreachable(limitBytes: Int, smallestBytes: Int)

    public var description: String {
        switch self {
        case .sizeLimitUnreachable(let limit, let smallest):
            return "ファイルの大きさを \(ByteSize.label(limit)) 以内にできません（文字が読める下限まで下げて \(ByteSize.label(smallest))）。上限を上げるか、ページを分けて書き出してください"
        case .loadFailed(let path): return "画像を読み込めません: \(path)"
        case .renderFailed: return "画像の生成に失敗しました"
        case .presetInvalid(let reason): return "プリセット定義が不正です: \(reason)"
        case .exportFailed(let reason): return "書き出しに失敗しました: \(reason)"
        }
    }
}

// MARK: - 各段の protocol

public protocol DocumentRectifier {
    /// 読み込み（EXIF回転適用）→ 書類検出 → 台形補正 → 正立化。検出失敗は全面フォールバック（throwしない）。
    func rectify(imageAt url: URL) throws -> PageImage
}

public protocol TextRecognizer {
    func recognize(_ page: PageImage) throws -> [OCRItem]
}

public protocol DocumentClassifying {
    /// - allowCards: false ならカード類（`isID1Card`）を種別にしない（紙の大きさの PDF ページ・0.3.0）。
    func classify(ocr: [OCRItem], presets: [DocumentPreset], allowCards: Bool) -> ClassificationResult
}

public extension DocumentClassifying {
    func classify(ocr: [OCRItem], presets: [DocumentPreset]) -> ClassificationResult {
        classify(ocr: ocr, presets: presets, allowCards: true)
    }
}

public protocol FieldDetecting {
    func detect(_ id: DetectorID, page: PageImage, ocr: [OCRItem]) throws -> [DetectedField]
}

public protocol MaskRendering {
    /// ラスタ焼き込み: 新規ビットマップに基準画像を描き、マスクを完全不透明（黒）で塗って返す。
    /// α合成・注釈・レイヤーは禁止（core-design.md §4）。
    /// 文字入れ（0.3.0）: 焼き込み順は 基準画像 → 文字 → マスク → ブラシ（マスクは常に文字の上）。
    func burnIn(page: PageImage, texts: [TextBox], masks: [NormRect], strokes: [BrushStroke]) throws -> CGImage
}

public extension MaskRendering {
    func burnIn(page: PageImage, masks: [NormRect], strokes: [BrushStroke]) throws -> CGImage {
        try burnIn(page: page, texts: [], masks: masks, strokes: strokes)
    }
}

public protocol Exporting {
    /// メタデータなしで出力する（EXIF/GPS/サムネイル引き継ぎ禁止）。
    /// PDF は焼き込み済みラスタのみ埋め込み、テキスト層はマスク交差 OCRItem を除外して合成。
    func export(_ pages: [RenderedPage], options: ExportOptions, to url: URL) throws
}
