import Foundation
import CoreGraphics

/// マスク候補（自動生成）。isOn の最終決定はユーザー（確認UI必須・設計書§1.5）。
public struct MaskCandidate: Identifiable, Sendable, Equatable, Codable {
    public enum Source: Equatable, Sendable {
        case fixedRegion
        case detector(DetectorID)
        /// 文字の形・見出しで見つけた項目（書類の種類を問わない・初期値は必ずオフ）
        case found(FieldKind)
    }

    public let id: UUID
    public let ruleID: String
    public let label: String
    /// 表示名の英訳（WP-9）。nil はja(label)へフォールバック。iOS英語UIで使用。
    public let labelEn: String?
    /// 基準画像正規化・左下原点。**rule.effectivePadding 適用済み**の最終マスク矩形。
    /// 確認UIでユーザーが移動・リサイズできる（自動検出が完璧でない前提・設計書§1.5）。
    public var box: NormRect
    public let source: Source
    public let confidence: Float?
    /// 初期値 = rule.defaultOn。確認UIでユーザーが編集する。
    public var isOn: Bool
    public let basis: String
    /// 根拠の英訳（WP-9）。nil はja(basis)へフォールバック。iOS英語UIで使用。
    public let basisEn: String?

    public init(ruleID: String, label: String, box: NormRect, source: Source,
                confidence: Float?, isOn: Bool, basis: String,
                labelEn: String? = nil, basisEn: String? = nil) {
        self.id = UUID()
        self.ruleID = ruleID
        self.label = label
        self.labelEn = labelEn
        self.box = box
        self.source = source
        self.confidence = confidence
        self.isOn = isOn
        self.basis = basis
        self.basisEn = basisEn
    }
}

public extension MaskCandidate {
    /// 「見つかった項目」の種類（プリセットのルールから出た候補なら nil）。
    var foundKind: FieldKind? {
        if case .found(let kind) = source { return kind }
        return nil
    }

    /// 見つかった項目を候補にする。**初期値は必ずオフ**。
    init(found f: TextFieldFinder.Found) {
        self.init(ruleID: f.kind.ruleID, label: "\(f.kind.label)（\(f.maskedDescription)）",
                  box: f.box.padded(by: 0.005), source: .found(f.kind), confidence: f.confidence,
                  isOn: false, basis: f.kind.basis,
                  labelEn: "\(f.kind.labelEn) (\(f.maskedDescription))", basisEn: f.kind.basisEn)
    }
}

// MARK: - 永続化（WP-13）
//
// 保存・復元では `id` を**保持する**（Codable 合成の init(from:) は stored property を
// そのまま読むため、上の `init` が振る新規 UUID は使われない）。確認UIの選択状態や
// アプリ層の差分更新が id で紐づくため、開き直したときに同一性が保たれることが要件。

extension MaskCandidate.Source: Codable {
    private enum CodingKeys: String, CodingKey { case kind, detector, field }
    /// JSON 上の表現: `{"kind":"fixedRegion"}` / `{"kind":"detector","detector":"myNumber12"}`
    private enum Kind: String, Codable { case fixedRegion, detector, found }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Kind.self, forKey: .kind) {
        case .fixedRegion:
            self = .fixedRegion
        case .detector:
            self = .detector(try c.decode(DetectorID.self, forKey: .detector))
        case .found:
            self = .found(try c.decode(FieldKind.self, forKey: .field))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .fixedRegion:
            try c.encode(Kind.fixedRegion, forKey: .kind)
        case .detector(let id):
            try c.encode(Kind.detector, forKey: .kind)
            try c.encode(id, forKey: .detector)
        case .found(let kind):
            try c.encode(Kind.found, forKey: .kind)
            try c.encode(kind, forKey: .field)
        }
    }
}

/// 手動マスク（確認UIでの矩形追加＋ブラシ）。座標は基準画像正規化・左下原点。
public struct BrushStroke: Sendable, Equatable, Codable {
    public var points: [CGPoint]     // 正規化座標
    public var width: Double         // 正規化（画像短辺比）
    public init(points: [CGPoint], width: Double) {
        self.points = points
        self.width = width
    }
}

public extension BrushStroke {
    /// 焼き込むときの線の太さ（ピクセル）。焼き込み（MaskRenderer）と重なり判定で同じ値を使う。
    func pixelLineWidth(in size: CGSize) -> CGFloat {
        max(1, CGFloat(width) * min(size.width, size.height))
    }

    /// このブラシが塗る範囲が、矩形（正規化）に少しでもかかるか。
    /// 検索可能PDFのテキスト層から、ブラシで塗った下の文字を外すために使う（安全側: 縁の 1px 分だけ広めに取る）。
    /// 判定はピクセル座標で行う（太さが短辺比で、縦横で正規化の縮尺が違うため）。
    func intersects(_ rect: NormRect, imageSize size: CGSize) -> Bool {
        guard !points.isEmpty, size.width > 0, size.height > 0 else { return false }
        let box = CoordinateSpace.pixelRect(rect, in: size)
        let reach = pixelLineWidth(in: size) / 2 + 1
        let pts = points.map { CoordinateSpace.pixelPoint($0, in: size) }
        if pts.count == 1 { return Self.distance(from: pts[0], to: box) <= reach }
        for (a, b) in zip(pts, pts.dropFirst()) where Self.distance(fromSegment: a, b, to: box) <= reach {
            return true
        }
        return false
    }

    /// 点から矩形までの距離（中なら 0）。
    private static func distance(from p: CGPoint, to r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// 線分から矩形までの距離（交われば 0）。
    private static func distance(fromSegment a: CGPoint, _ b: CGPoint, to r: CGRect) -> CGFloat {
        if r.contains(a) || r.contains(b) { return 0 }
        let corners = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                       CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        var best = min(distance(from: a, to: r), distance(from: b, to: r))
        for (c, d) in zip(corners, corners.dropFirst() + [corners[0]]) {
            if segmentsCross(a, b, c, d) { return 0 }
            best = min(best, distance(from: c, toSegment: a, b))
        }
        return best
    }

    private static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let vx = b.x - a.x, vy = b.y - a.y
        let len2 = vx * vx + vy * vy
        let t = len2 == 0 ? 0 : max(0, min(1, ((p.x - a.x) * vx + (p.y - a.y) * vy) / len2))
        let dx = p.x - (a.x + t * vx), dy = p.y - (a.y + t * vy)
        return (dx * dx + dy * dy).squareRoot()
    }

    private static func segmentsCross(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> Bool {
        func side(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> CGFloat { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        let d1 = side(c, d, a), d2 = side(c, d, b), d3 = side(a, b, c), d4 = side(a, b, d)
        return (d1 * d2 < 0) && (d3 * d4 < 0)
    }
}

public struct ManualMask: Sendable, Equatable, Codable {
    public var rects: [NormRect] = []
    public var strokes: [BrushStroke] = []
    public init() {}
}
