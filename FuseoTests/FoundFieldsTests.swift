import XCTest
import MaskingCore
@testable import Fuseo

/// 「見つかった項目」（docs/field-selection-design.md）の選び方。
@MainActor
final class FoundFieldsTests: XCTestCase {
    private func found(_ kind: FieldKind, y: Double) -> MaskCandidate {
        MaskCandidate(found: .init(kind: kind, box: NormRect(x: 0.1, y: y, w: 0.3, h: 0.05), confidence: 1,
                                   maskedDescription: "AB***"))
    }
    private func makePage() -> PageState {
        let ruled = TestFixtures.candidate(ruleID: "x.num", source: .detector(.myNumber12), isOn: true)
        return PageState(sourceURL: URL(fileURLWithPath: "/dev/null"),
                         analyzed: TestFixtures.analyzedPage(candidates: [
                            ruled, found(.phone, y: 0.1), found(.address, y: 0.3), found(.address, y: 0.5), found(.name, y: 0.7)]))
    }

    func test_startsOff_andGroupsByKind() {
        let page = makePage()
        XCTAssertEqual(page.autoMaskCount, 1, "オンなのは従来の候補だけ")
        XCTAssertEqual(page.ruledCandidates.map(\.ruleID), ["x.num"])
        XCTAssertEqual(page.foundGroups.map(\.kind), [.name, .address, .phone])
        XCTAssertEqual(page.foundGroups.map(\.items.count), [1, 2, 1])
    }

    func test_setFound_togglesOnlyThatKind_andNotifies() {
        let page = makePage()
        var edits = 0
        page.onEdit = { edits += 1 }
        page.setFound(.address, on: true)
        XCTAssertEqual(page.analyzed.candidates.filter(\.isOn).compactMap(\.foundKind), [.address, .address])
        XCTAssertTrue(page.candidatesEdited)
        XCTAssertEqual(edits, 1)
        page.setFound(.address, on: true)
        XCTAssertEqual(edits, 1, "変わらないときは保存を起こさない")
        page.setFound(.address, on: false)
        XCTAssertEqual(page.autoMaskCount, 1)
    }

    func test_identityWarning_needsTwoKinds() {
        let page = makePage()
        page.setFound(.address, on: true)
        XCTAssertFalse(page.hidesSeveralIdentityFields, "住所 2 件は 1 種類")
        page.setFound(.phone, on: true)
        XCTAssertFalse(page.hidesSeveralIdentityFields)
        page.setFound(.name, on: true)
        XCTAssertTrue(page.hidesSeveralIdentityFields)
    }

    func test_tapOnImage_turnsOnFoundField_butOnlySelectsRuledCandidate() {
        let page = makePage()
        let phone = page.foundGroups.last!.items[0].id
        page.tapCandidate(phone)
        XCTAssertEqual(page.selectedCandidateID, phone)
        XCTAssertEqual(page.autoMaskCount, 2)
        page.tapCandidate(phone)
        XCTAssertEqual(page.autoMaskCount, 2, "もう一度押しても外れない（外すのはダブルクリックか一覧）")
        let ruled = page.ruledCandidates[0].id
        page.tapCandidate(ruled)
        XCTAssertEqual(page.selectedCandidateID, ruled)
        XCTAssertEqual(page.autoMaskCount, 2)
    }
}
