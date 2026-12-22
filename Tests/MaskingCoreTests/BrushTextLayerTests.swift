import XCTest
import CoreGraphics
import CoreText
import PDFKit
@testable import MaskingCore

/// ブラシで塗った下の文字が、検索可能PDFのテキスト層に残らないこと（core-design.md §4）。
/// 実際の文字認識（Vision）で読んだ結果を使い、アプリの書き出し（ExportService）と同じ手順で PDF を作る。
final class BrushTextLayerTests: XCTestCase {

    /// 白地に 2 行の文字を描いた画像（上: 残す行、下: 塗る行）。
    private func textImage() -> CGImage {
        let w = 1200, h = 600
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 90, nil)
        for (text, y) in [("KEEP 2468", 400.0), ("SECRET 135790", 130.0)] {
            let attributed = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
            ])
            ctx.textPosition = CGPoint(x: 80, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(attributed), ctx)
        }
        return ctx.makeImage()!
    }

    /// アプリの ExportService.export と同じ手順（RenderedPage.burnedIn → FileExporter）で PDF を作り、文字を取り出す。
    private func exportedText(page: PageImage, ocr: [OCRItem], manual: ManualMask) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fuseo-brush-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let analyzed = AnalyzedPage(page: page, ocr: ocr,
                                    classification: ClassificationResult(type: .generic, score: 0, ranking: []),
                                    preset: try XCTUnwrap(PresetStore.preset(for: .generic, in: try PresetStore.loadAll())),
                                    candidates: [], manual: manual)
        let rendered = try RenderedPage.burnedIn(analyzed, renderer: RasterMaskRenderer())
        try FileExporter().export([rendered], options: ExportOptions(format: .pdf, searchableText: true), to: url)
        return PDFDocument(url: url)?.string ?? ""
    }

    func test_brushedText_isNotInSearchableLayer() throws {
        let page = PageImage(cgImage: textImage(), sourceURL: nil, rectified: true, quadConfidence: 1)
        let ocr = try VisionTextRecognizer().recognize(page)
        let secret = try XCTUnwrap(ocr.first { $0.text.contains("SECRET") }, "文字認識が塗る行を読めていること: \(ocr.map(\.text))")
        XCTAssertTrue(ocr.contains { $0.text.contains("KEEP") }, "文字認識が残す行を読めていること")

        // 塗る行の中央を、行の端から端までブラシでなぞる（太さは行の高さより少し太く）
        var brush = ManualMask()
        let midY = secret.box.y + secret.box.h / 2
        brush.strokes = [BrushStroke(points: [CGPoint(x: secret.box.x - 0.02, y: midY),
                                              CGPoint(x: secret.box.x + secret.box.w + 0.02, y: midY)],
                                     width: secret.box.h * 1.6)]
        let brushed = try exportedText(page: page, ocr: ocr, manual: brush)
        print("【ブラシで塗った PDF から取れた文字】\(brushed.replacingOccurrences(of: "\n", with: " / "))")

        // 比較: 同じ行を四角のマスクで塗る
        var rect = ManualMask()
        rect.rects = [secret.box]
        let rected = try exportedText(page: page, ocr: ocr, manual: rect)
        print("【四角で塗った PDF から取れた文字】\(rected.replacingOccurrences(of: "\n", with: " / "))")

        XCTAssertFalse(rected.contains("SECRET") || rected.contains("135790"), "四角で塗った行は PDF に入らない")
        XCTAssertTrue(brushed.contains("KEEP"), "塗っていない行は検索できる")
        XCTAssertFalse(brushed.contains("SECRET") || brushed.contains("135790"), "ブラシで塗った行は PDF に入らない")
    }

    // MARK: - 重なり判定（ピクセル座標・安全側）

    private let size = CGSize(width: 1000, height: 500)          // 短辺 500px
    private let box = NormRect(x: 0.4, y: 0.4, w: 0.2, h: 0.2)   // px: x 400…600, y 200…300

    func test_stroke_crossingBoxWithoutEndpointsInside_intersects() {
        let stroke = BrushStroke(points: [CGPoint(x: 0.1, y: 0.5), CGPoint(x: 0.9, y: 0.5)], width: 0.01)
        XCTAssertTrue(stroke.intersects(box, imageSize: size))
        let diagonal = BrushStroke(points: [CGPoint(x: 0.35, y: 0.3), CGPoint(x: 0.65, y: 0.7)], width: 0.002)
        XCTAssertTrue(diagonal.intersects(box, imageSize: size), "端点が外でも、枠を斜めに横切れば重なる")
    }

    func test_stroke_edgeTouchingByItsWidth_intersects() {
        // 中心線は枠の 20px 上（y=320px）。太さ 50px（半径 25px）なら枠に届く
        let near = BrushStroke(points: [CGPoint(x: 0.4, y: 0.64), CGPoint(x: 0.6, y: 0.64)], width: 0.1)
        XCTAssertTrue(near.intersects(box, imageSize: size))
        // 同じ線でも太さ 10px（半径 5px）なら届かない
        let thin = BrushStroke(points: [CGPoint(x: 0.4, y: 0.64), CGPoint(x: 0.6, y: 0.64)], width: 0.02)
        XCTAssertFalse(thin.intersects(box, imageSize: size))
    }

    func test_stroke_widthIsMeasuredOnShortSide_notStretchedHorizontally() {
        // 枠の左 30px（x=370px）を縦に通る線。太さは短辺比 0.1 = 50px（半径 25px）で、届かない。
        // 正規化のまま比べると横は 0.03 < 0.05 で「重なる」と誤るので、ピクセルで判定していることを見る
        let stroke = BrushStroke(points: [CGPoint(x: 0.37, y: 0.1), CGPoint(x: 0.37, y: 0.9)], width: 0.1)
        XCTAssertFalse(stroke.intersects(box, imageSize: size))
    }

    func test_singlePointStroke_intersectsWhenDotReachesBox() {
        let dot = BrushStroke(points: [CGPoint(x: 0.39, y: 0.5)], width: 0.1)     // 枠の左 10px・半径 25px
        XCTAssertTrue(dot.intersects(box, imageSize: size))
        let far = BrushStroke(points: [CGPoint(x: 0.2, y: 0.5)], width: 0.1)
        XCTAssertFalse(far.intersects(box, imageSize: size))
        XCTAssertFalse(BrushStroke(points: [], width: 0.1).intersects(box, imageSize: size))
    }

    /// 透かし・カラーモードを付けた書き出し（Exporter がページを作り直す経路）でも、ブラシの除外が落ちないこと。
    func test_brushExclusion_survivesWatermarkAndColorMode() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fuseo-brush-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = textImage()
        let secret = OCRItem(text: "SECRET", box: NormRect(x: 0.1, y: 0.2, w: 0.5, h: 0.15), confidence: 1, upright: true)
        let keep = OCRItem(text: "KEEP", box: NormRect(x: 0.1, y: 0.65, w: 0.3, h: 0.15), confidence: 1, upright: true)
        let stroke = BrushStroke(points: [CGPoint(x: 0.1, y: 0.27), CGPoint(x: 0.6, y: 0.27)], width: 0.05)
        let page = RenderedPage(image: image, ocrItems: [secret, keep], maskRects: [], maskStrokes: [stroke])
        var options = ExportOptions(format: .pdf, searchableText: true)
        options.colorMode = .grayscale
        options.watermark = Watermark(text: "TEST")
        try FileExporter().export([page], options: options, to: url)
        let text = PDFDocument(url: url)?.string ?? ""
        XCTAssertTrue(text.contains("KEEP"))
        XCTAssertFalse(text.contains("SECRET"))
    }
}
