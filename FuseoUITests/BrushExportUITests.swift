import AppKit
import PDFKit
import XCTest

/// 層2: 画面でブラシを引き、保存パネルから検索可能PDFを保存して、塗った下の文字が取れないことを確かめる
/// （0.4.1 までの不具合の、操作から保存までの通し確認。文字は合成画像で、実物の書類は使わない）。
final class BrushExportUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }
    override func tearDown() {
        app?.terminate(); app = nil
        cleanup.forEach { try? FileManager.default.removeItem(at: $0) }
        super.tearDown()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func waitHittable(_ e: XCUIElement, _ timeout: TimeInterval = 15) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if e.exists && e.isHittable { return true }
            app.activate()
            usleep(150_000)
        }
        return e.exists && e.isHittable
    }

    private var cleanup: [URL] = []

    private func launch(_ fixture: URL) {
        cleanup.append(fixture)
        app = XCUIApplication()
        app.launchArguments += ["--uitest", "--uitest-fixture", fixture.path]
        app.launch()
        app.activate()
    }

    /// 書き出しシートから検索可能PDFを保存し、PDF から取れる文字を返す。
    private func exportSearchableText() throws -> String {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuseo-export-\(UUID().uuidString).pdf")
        cleanup.append(out)
        let export = element("review.exportButton")
        XCTAssertTrue(waitHittable(export))
        export.click()
        let confirm = element("export.confirmButton")
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), "書き出しシートが出ない")
        let searchable = app.checkBoxes["export.searchable"].firstMatch
        XCTAssertTrue(waitHittable(searchable), "検索可能PDFの切り替えが出ない")
        if (searchable.value as? Int) == 0 { searchable.click() }
        XCTAssertEqual(searchable.value as? Int, 1, "検索可能PDFがオンにならない")
        XCTAssertTrue(waitHittable(confirm))
        confirm.click()

        // 保存パネル: ⌘⇧G で保存先を指定する（貼り付けを使い、入力ソースの影響を避ける）
        sleep(2)
        app.typeKey("g", modifierFlags: [.command, .shift])
        sleep(1)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(out.path, forType: .string)
        app.typeKey("a", modifierFlags: .command)
        app.typeKey("v", modifierFlags: .command)
        sleep(1)
        app.typeKey(.return, modifierFlags: [])
        sleep(1)
        app.typeKey(.return, modifierFlags: [])

        let deadline = Date().addingTimeInterval(15)
        while !FileManager.default.fileExists(atPath: out.path) && Date() < deadline { usleep(200_000) }
        return try XCTUnwrap(PDFDocument(url: out)?.string, "PDF が保存されていない")
    }

    func test_brushThenSaveSearchablePDF_coveredTextIsGone() throws {
        launch(UITestFixture.makeTextPNG(top: "KEEP 2468", bottom: "SECRET 1357"))

        let brush = element("review.tool.brush")
        XCTAssertTrue(brush.waitForExistence(timeout: 25), "Review へ進んでいない")
        XCTAssertTrue(waitHittable(brush))
        brush.click()

        // 下の行（ページの高さの 70% 付近）をブラシで横に塗る
        let page = element("review.page")
        XCTAssertTrue(page.waitForExistence(timeout: 8), "ページが見つからない")
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.70))
            .press(forDuration: 0.3, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.70)))
        XCTAssertTrue(element("review.manual.delete.0").waitForExistence(timeout: 8), "ブラシが一覧に出ない")

        let text = try exportSearchableText()
        XCTAssertTrue(text.contains("KEEP"), "塗っていない文字は検索できるはず: \(text)")
        XCTAssertFalse(text.contains("SECRET") || text.contains("1357"), "塗った文字が PDF に残っている: \(text)")
    }

    /// 見つかった項目（電話番号）は最初はオフで、一覧で選ぶと塗られ、PDF の文字からも消える。
    func test_chooseFoundPhoneNumber_thenItIsGoneFromThePDF() throws {
        launch(UITestFixture.makeTextPNG(top: "KEEP SAMPLE", bottom: "03-0000-0000"))
        let toggle = app.checkBoxes["review.found.phone.toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 25), "見つかった項目に電話番号が出ない")
        XCTAssertEqual(toggle.value as? Int, 0, "最初はオフのはず")
        XCTAssertTrue(waitHittable(toggle))
        toggle.click()
        XCTAssertEqual(toggle.value as? Int, 1)
        let text = try exportSearchableText()
        XCTAssertTrue(text.contains("KEEP"), "選んでいない文字は残る: \(text)")
        XCTAssertFalse(text.contains("0000"), "選んだ電話番号が PDF に残っている: \(text)")
    }
}
