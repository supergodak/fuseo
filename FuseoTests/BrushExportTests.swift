import CoreGraphics
import PDFKit
import XCTest
import MaskingCore
@testable import Fuseo

/// アプリの書き出し（ExportService）を通しても、ブラシで塗った下の文字が検索可能PDFに残らないこと。
/// コアの判定は `BrushTextLayerTests`。ここはアプリ層がブラシを渡し忘れないことを見張る（0.4.1 までの不具合）。
@MainActor
final class BrushExportTests: XCTestCase {
    func test_exportService_brushedTextIsNotInSearchablePDF() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuseo-brush-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }

        let base = TestFixtures.analyzedPage()
        let page = PageImage(cgImage: TestFixtures.cgImage(width: 800, height: 400),
                             sourceURL: nil, rectified: true, quadConfidence: 1)
        let keep = OCRItem(text: "KEEP", box: NormRect(x: 0.1, y: 0.7, w: 0.4, h: 0.1), confidence: 1, upright: true)
        let secret = OCRItem(text: "SECRET", box: NormRect(x: 0.1, y: 0.2, w: 0.4, h: 0.1), confidence: 1, upright: true)
        var manual = ManualMask()
        manual.strokes = [BrushStroke(points: [CGPoint(x: 0.1, y: 0.25), CGPoint(x: 0.5, y: 0.25)], width: 0.1)]
        let analyzed = AnalyzedPage(page: page, ocr: [keep, secret], classification: base.classification,
                                    preset: base.preset, candidates: [], manual: manual)

        try ExportService().export(pages: [analyzed],
                                   options: ExportOptions(format: .pdf, searchableText: true), to: url)

        let text = try XCTUnwrap(PDFDocument(url: url)?.string)
        XCTAssertTrue(text.contains("KEEP"), "塗っていない文字は検索できる")
        XCTAssertFalse(text.contains("SECRET"), "ブラシで塗った文字は PDF に入らない")
    }
}
