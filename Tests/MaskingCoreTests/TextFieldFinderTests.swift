import CoreGraphics
import XCTest
@testable import MaskingCore

/// 書類の種類を問わず、文字の形と見出しで項目を探す（docs/field-selection-design.md）。文字はすべて架空。
final class TextFieldFinderTests: XCTestCase {
    private func item(_ text: String, x: Double = 0.1, y: Double = 0.5, w: Double = 0.3) -> OCRItem {
        OCRItem(text: text, box: NormRect(x: x, y: y, w: w, h: 0.02), confidence: 1, upright: true)
    }
    private func kind(_ text: String) -> FieldKind? { TextFieldFinder().find(in: [item(text)]).first?.kind }

    func test_shapes() {
        let cases: [(String, FieldKind?)] = [
            ("東京都千代田区見本町1丁目2番3号", .address), ("横浜市中区見本町4-5-6", .address),
            ("見本電力株式会社 東京都港区見本1-1-1", .address), ("見本町1丁目2番地", .address),
            ("〒100-0001", .postalCode), ("100-0001", .postalCode), ("〒100-0001 東京都千代田区見本1-2", .address),
            ("03-0000-0000", .phone), ("(03)0000-0000", .phone), ("090ー0000ー0000", .phone), ("09000000000", .phone),
            ("お問い合わせ 0120-000-000", .phone), ("taro@example.com", .email),
            ("1985年4月1日", .date), ("昭和60年4月1日生", .birthDate), ("令和元年5月1日", .date), ("2026/12/01", .date),
            ("普通 1234567", .code), ("AB-1234567-89", .code), ("AB12345678CD", .code), ("12345-67890-1-23", .code),
            ("03-0000-1234-5678-9012-3456", .code),          // 頭が電話の形でも、続きがあれば番号
            ("見本 花子 様", .name), ("氏名 見本 太郎", .name),
        ]
        for (text, expected) in cases { XCTAssertEqual(kind(text), expected, text) }
    }

    func test_doesNotPickUpOrdinaryText() {
        for text in ["ご利用金額 1,234,567円(税込)", "ご請求金額 8765円", "12345678円", "規約第12条に基づき、2026年度の申し込みを受け付けます。",
                     "お客様", "東京都公安委員会", "ご使用期間 11月5日〜12月4日", "運転免許証", "市区町村長の印", "氏名を変更したとき", "仕様",
                     "MITSUMORI", "令和8年度"] {
            XCTAssertNil(kind(text), text)
        }
    }

    func test_labelsNameTheValueToTheRightOrBelow() {
        let found = TextFieldFinder().find(in: [
            item("氏名", x: 0.1, y: 0.9, w: 0.05), item("見本 太郎", x: 0.25, y: 0.9, w: 0.1),
            item("生年月日", x: 0.1, y: 0.8, w: 0.08), item("1985年4月1日", x: 0.25, y: 0.8, w: 0.15),
            item("発行日", x: 0.5, y: 0.8, w: 0.06), item("2026年12月1日", x: 0.6, y: 0.8, w: 0.15),
            item("お名前", x: 0.1, y: 0.7, w: 0.06), item("見本 花子", x: 0.1, y: 0.67, w: 0.1),
            item("会員番号", x: 0.1, y: 0.5, w: 0.08), item("12345", x: 0.25, y: 0.5, w: 0.08),
        ])
        XCTAssertEqual(found.map(\.kind), [.name, .name, .birthDate, .code, .date])
        XCTAssertFalse(found.contains { $0.maskedDescription.contains("太郎") || $0.maskedDescription.contains("花子") },
                       "一覧の表示は一部を伏せる")
    }

    func test_buildingLineBelowAddressIsIncluded() {
        let found = TextFieldFinder().find(in: [
            item("東京都千代田区見本町1丁目2番3号", y: 0.60), item("見本マンション405号室", y: 0.57),
            item("見本ビル 101", x: 0.7, y: 0.57), item("以上", y: 0.54),
        ])
        XCTAssertEqual(found.map(\.kind), [.address, .address])
        XCTAssertEqual(found.map(\.box.x), [0.1, 0.1], "離れた列の文字は含めない")
    }

    func test_candidatesAreOffAndCarryBasisInBothLanguages() {
        for kind in FieldKind.allCases {
            let c = MaskCandidate(found: .init(kind: kind, box: NormRect(x: 0.1, y: 0.1, w: 0.1, h: 0.1),
                                               confidence: 1, maskedDescription: "AB***"))
            XCTAssertFalse(c.isOn)
            XCTAssertEqual(c.foundKind, kind)
            XCTAssertFalse(c.basis.isEmpty)
            XCTAssertFalse(try XCTUnwrap(c.basisEn).isEmpty)
            XCTAssertTrue(try XCTUnwrap(c.labelEn).allSatisfy(\.isASCII))
        }
    }

    func test_workDocument_usesVersion3OnlyWhenFoundFieldsExist_andRoundTrips() throws {
        let c = MaskCandidate(found: .init(kind: .address, box: NormRect(x: 0.1, y: 0.1, w: 0.1, h: 0.1),
                                           confidence: 1, maskedDescription: "東京***"))
        let page = WorkPage(index: 0, sourceName: "a.png", documentType: .generic, candidates: [c],
                            pixelWidth: 10, pixelHeight: 10)
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(WorkDocument(title: "a", createdAt: now, updatedAt: now, pages: [page]).schemaVersion, 3)
        let back = try JSONDecoder().decode(WorkPage.self, from: JSONEncoder().encode(page))
        XCTAssertEqual(back.candidates, [c])
    }

    /// 選んだ項目が、焼き込みと検索可能PDFの文字の両方から消えること（1 件目だけオンにする）。
    func test_turnedOnFieldIsBurnedInAndLeavesTheTextLayer() throws {
        let ocr = [item("東京都千代田区見本町1丁目2番3号", y: 0.6), item("03-0000-0000", y: 0.3)]
        var candidates = TextFieldFinder().find(in: ocr).map(MaskCandidate.init(found:))
        XCTAssertEqual(candidates.map(\.foundKind), [.address, .phone])
        candidates[0].isOn = true
        let ctx = CGContext(data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        let preset = try XCTUnwrap(PresetStore.preset(for: .generic, in: PresetStore.loadAll()))
        let page = AnalyzedPage(page: PageImage(cgImage: ctx.makeImage()!, sourceURL: nil, rectified: true, quadConfidence: 1),
                                ocr: ocr, classification: ClassificationResult(type: .generic, score: 0, ranking: []),
                                preset: preset, candidates: candidates)
        let rendered = try RenderedPage.burnedIn(page, renderer: RasterMaskRenderer())
        XCTAssertEqual(ocr.map(rendered.isMasked), [true, false])
    }
}
