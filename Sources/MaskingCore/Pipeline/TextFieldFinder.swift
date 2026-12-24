import Foundation

/// OCR の結果から、住所・電話番号などを**文字の形と見出しだけ**で探す（書類の種類を問わない）。
///
/// - 1 つの観測には 1 つの種類だけ付ける（長い番号の一部を電話や郵便番号と読まないため、前後の数字・ハイフンも見る）。
/// - 塗る単位は**観測全体**（行の一部だけを塗らない。テキスト層の除外と同じ安全側）。
/// - 見つからないことは普通にある（手書き・かすれ・縦書き）。完全さを約束しない。
public struct TextFieldFinder {
    public struct Found: Equatable, Sendable {
        public let kind: FieldKind
        public let box: NormRect
        public let confidence: Float
        /// 一覧で見分けるための、一部を伏せた表示。
        public let maskedDescription: String

        public init(kind: FieldKind, box: NormRect, confidence: Float, maskedDescription: String) {
            self.kind = kind
            self.box = box
            self.confidence = confidence
            self.maskedDescription = maskedDescription
        }
    }

    let tuning: PipelineTuning
    public init(tuning: PipelineTuning = PipelineTuning()) { self.tuning = tuning }

    public func find(in ocr: [OCRItem]) -> [Found] {
        let items = ocr.filter { !$0.text.isEmpty }
        let texts = items.map { Self.normalize($0.text) }
        var kinds = texts.map(Self.kindByShape)
        let labels = texts.map(Self.label)

        // 行（上から）と行内の並び（左から）。見出しの右・下の値を引くために添字で持つ。
        let lines = Self.lineIndices(items, tuning: tuning)
        for (l, line) in lines.enumerated() {
            for (p, i) in line.enumerated() {
                // 見出しと値がくっついた観測（「氏名見本太郎」）
                if kinds[i] == nil, labels[i] == nil, let k = Self.kindByLeadingLabel(texts[i]) { kinds[i] = k }
                guard let label = labels[i] else { continue }
                var value: Int?
                if p + 1 < line.count {
                    let next = line[p + 1]
                    let gap = items[next].box.x - (items[i].box.x + items[i].box.w)
                    if labels[next] == nil, gap < 0.35 { value = next }
                }
                if value == nil, l + 1 < lines.count {
                    // すぐ下の行で、左端がそろっているもの
                    value = lines[l + 1].first {
                        labels[$0] == nil && Self.isDirectlyBelow(items[$0].box, items[i].box)
                    }
                }
                guard let v = value, Self.accepts(texts[v], as: label) else { continue }
                // 形で決まった種類より見出しを優先するのは、日付→生年月日と、番号の種類違いだけ
                if kinds[v] == nil || (label == .birthDate && kinds[v] == .date)
                    || (label == .code && (kinds[v] == .phone || kinds[v] == .postalCode)) {
                    kinds[v] = label
                }
            }
        }

        // 住所のすぐ下の行（建物名・部屋番号だけの行）
        for (l, line) in lines.enumerated().dropLast() {
            for i in line where kinds[i] == .address {
                for j in lines[l + 1] where kinds[j] == nil && labels[j] == nil
                    && Self.isDirectlyBelow(items[j].box, items[i].box) && Self.looksLikeBuilding(texts[j]) {
                    kinds[j] = .address
                }
            }
        }

        let order = Dictionary(uniqueKeysWithValues: FieldKind.allCases.enumerated().map { ($1, $0) })
        return lines.flatMap { $0 }.compactMap { i in
            kinds[i].map { Found(kind: $0, box: items[i].box, confidence: items[i].confidence,
                                 maskedDescription: Self.masked(texts[i])) }
        }
        .enumerated()
        .sorted { (order[$0.element.kind]!, $0.offset) < (order[$1.element.kind]!, $1.offset) }
        .map(\.element)
    }

    // MARK: - 形

    /// NFKC・空白除去・数字の間の横棒を「-」にそろえる。
    static func normalize(_ s: String) -> String {
        let t = s.precomposedStringWithCompatibilityMapping.filter { !$0.isWhitespace }
        return t.replacingOccurrences(of: "(?<=[0-9A-Z)])[‐‑‒–—―−ー](?=[0-9A-Z(])", with: "-", options: .regularExpression)
    }

    private static func has(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: .regularExpression) != nil
    }

    private static let kanji = "[\\p{Han}ぁ-んァ-ヶー々]"
    private static let prefecture = "(東京都|北海道|京都府|大阪府|神奈川県|和歌山県|鹿児島県|\\p{Han}{2}県)"

    static func kindByShape(_ s: String) -> FieldKind? {
        if has(s, "[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\\.[A-Za-z0-9.]+") { return .email }
        if isAddress(s) { return .address }
        if has(s, "((明治|大正|昭和|平成|令和)(\\d{1,2}|元)|\\d{4})年\\d{1,2}月\\d{1,2}日")
            || has(s, "(?<![\\d-])(19|20)\\d{2}([/.-])\\d{1,2}\\2\\d{1,2}(?![\\d-])") {
            return has(s, "日生|生年月日|生まれ") ? .birthDate : .date
        }
        if has(s, "〒\\d{3}-?\\d{4}(?!\\d)") || has(s, "^\\d{3}-\\d{4}$") { return .postalCode }
        if isPhone(s) { return .phone }
        if isCode(s) { return .code }
        return nil
    }

    private static func isAddress(_ s: String) -> Bool {
        guard s.count <= 80 else { return false }
        if has(s, prefecture + kanji + "{0,8}[市区町村郡]") { return true }
        if has(s, "[市区町村郡]" + kanji + "{0,12}\\d{1,4}(丁目|番|号|-\\d|$)"), !has(s, "区分|市場|第\\d") { return true }
        return has(s, "\\d+丁目") || has(s, "\\d+番地") || has(s, "\\d+番\\d+号")
    }

    private static func isPhone(_ s: String) -> Bool {
        let pattern = "(?<![\\d-])\\(?0\\d{1,4}[-()]{1,2}\\d{1,4}[-)]\\d{3,4}(?![\\d-])|(?<![\\d-])0[5789]0\\d{8}(?![\\d-])"
        guard let r = s.range(of: pattern, options: .regularExpression) else { return false }
        let digits = s[r].filter(\.isNumber).count
        return digits == 10 || digits == 11
    }

    private static func isCode(_ s: String) -> Bool {
        // 数字だけの長い連続（カンマ区切りの金額は連続にならない）。「円」が続くものは金額
        if has(s, "(?<![\\d,.])\\d{7,}(?![\\d円])") { return true }
        var from = s.startIndex
        while let r = s.range(of: "[A-Z0-9]+(-[A-Z0-9]+)*", options: .regularExpression, range: from..<s.endIndex) {
            let token = s[r]
            let digits = token.filter(\.isNumber).count
            let letters = token.contains(where: \.isLetter)
            if digits >= 4, (letters && token.count >= 8) || (token.contains("-") && digits >= 7) { return true }
            from = r.upperBound
        }
        return false
    }

    private static func looksLikeBuilding(_ s: String) -> Bool {
        s.count <= 40 && has(s, "マンション|ハイツ|コーポ|アパート|ビル|荘|レジデンス|ハイム|メゾン|タワー|団地|号室|号棟|\\d階|\\d+F|\\d{3,4}$")
    }

    // MARK: - 見出し

    private static let labelWords: [(FieldKind, String)] = [
        (.name, "(お)?(氏名|名前|なまえ)|フリガナ|ふりがな|カナ氏名|氏名カナ|契約者名|(ご)?契約者(氏名|名)|申込者(氏名)?|世帯主(氏名)?|被保険者(氏名|名)"),
        (.birthDate, "生年月日|生年"),
        (.address, "(ご|現)?住所|住居地|所在地|(ご)?使用場所|本籍(地)?|送付先"),
        (.postalCode, "郵便番号|〒"),
        (.phone, "(ご)?(電話|自宅|携帯)(電話)?(番号)?|TEL|Tel|連絡先"),
        (.email, "(E-?)?(メール|mail|MAIL)(アドレス)?|e-mail"),
        (.code, "\\p{Han}{0,8}(お客(様|さま))?\\p{Han}{0,8}(番号|記号|コード)|ID|No\\.?"),
    ]
    private static let labelTail = "[::()()【】\\[\\]*※]*"

    /// 観測の全体が見出しか。
    static func label(_ s: String) -> FieldKind? {
        guard s.count <= 16 else { return nil }
        return labelWords.first { has(s, "^\(labelTail)(\($0.1))\(labelTail)$") }?.0
    }

    /// 見出しで始まり、値が続く観測。または敬称で終わる宛名。
    static func kindByLeadingLabel(_ s: String) -> FieldKind? {
        guard s.count <= 40 else { return nil }
        if has(s, "^(氏名|お名前)[::]?.{2,}"), !has(s, "^(氏名|お名前)[::]?(を|が|に|の|は|と|・|、|及び|または|又は|変更|欄)") { return .name }
        if has(s, "^.{2,20}(様|殿)$"), !has(s, "(客|皆|貴|奥|同|各)(様|殿)$|様式|仕様") { return .name }
        return nil
    }

    /// 見出しの右・下の文字を、その項目の値とみなしてよいか。
    private static func accepts(_ s: String, as kind: FieldKind) -> Bool {
        let digits = s.filter(\.isNumber).count
        switch kind {
        case .name: return s.count >= 2 && s.count <= 30 && digits == 0
        case .address: return s.count >= 4 && s.count <= 80
        case .birthDate: return digits >= 3 && has(s, "[年/.-]")
        case .postalCode: return digits == 7
        case .phone: return digits == 10 || digits == 11
        case .email: return s.contains("@")
        case .code: return digits >= 3 && !has(s, "円|年|月")
        case .date: return false
        }
    }

    // MARK: - 並び

    private static func lineIndices(_ items: [OCRItem], tuning: PipelineTuning) -> [[Int]] {
        // groupIntoLines と同じ規則で、添字のまま行に分ける
        var lines: [[Int]] = []
        let sorted = items.indices.sorted { items[$0].box.midY > items[$1].box.midY }
        for i in sorted {
            if let last = lines.last?.last, VisionFieldDetector.isSameLine(items[last], items[i], tuning: tuning) {
                lines[lines.count - 1].append(i)
            } else {
                lines.append([i])
            }
        }
        return lines.map { $0.sorted { items[$0].box.x < items[$1].box.x } }
    }

    private static func isDirectlyBelow(_ b: NormRect, _ a: NormRect) -> Bool {
        let gap = a.y - (b.y + b.h)
        return abs(a.x - b.x) < 0.05 && gap < 1.5 * max(a.h, b.h)
    }

    /// 一部を伏せた表示。先頭 2 文字だけ残す（番号は末尾 2 桁も）。
    static func masked(_ s: String) -> String {
        guard s.count > 4 else { return String(s.prefix(1)) + "***" }
        let tail = s.last?.isNumber == true && s.count > 6 ? String(s.suffix(2)) : ""
        return s.prefix(2) + "***" + tail
    }
}

private extension NormRect {
    var midY: Double { y + h / 2 }
}
