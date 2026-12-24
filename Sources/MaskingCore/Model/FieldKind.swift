import Foundation

/// 書類の種類を問わず、文字の形や見出しで見つける項目の種類（docs/field-selection-design.md）。
/// これで見つけた候補は**すべて初期値オフ**。塗るかどうかは利用者が選ぶ。
public enum FieldKind: String, Codable, CaseIterable, Sendable {
    // 並びは確認画面の表示順
    case name, address, postalCode, birthDate, phone, email, code, date

    /// 候補の ruleID（プリセットのルールと衝突しない接頭辞）。
    public var ruleID: String { "found.\(rawValue)" }

    public var label: String {
        switch self {
        case .name: return "氏名"
        case .address: return "住所"
        case .postalCode: return "郵便番号"
        case .birthDate: return "生年月日"
        case .phone: return "電話番号"
        case .email: return "メールアドレス"
        case .code: return "番号・コード"
        case .date: return "日付"
        }
    }

    public var labelEn: String {
        switch self {
        case .name: return "Name"
        case .address: return "Address"
        case .postalCode: return "Postal code"
        case .birthDate: return "Date of birth"
        case .phone: return "Phone number"
        case .email: return "Email address"
        case .code: return "Numbers and codes"
        case .date: return "Dates"
        }
    }

    /// 根拠（全候補に必須）。
    public var basis: String {
        switch self {
        case .name, .address, .birthDate:
            return "本人確認で提出先が使うことの多い項目。提出先が不要とする場合だけ隠す"
        case .postalCode:
            return "住所の一部。住所を隠すときは一緒に隠さないと地域が分かる"
        case .phone, .email:
            return "連絡先は本人確認に使わないことが多い。提出先が求めていなければ隠すのが安全"
        case .code:
            return "お客様番号・口座番号・証書の番号などの可能性がある。提出先が求めていなければ隠すのが安全"
        case .date:
            return "発行日や有効期限は提出先が確かめることが多い。提出先が不要とする場合だけ隠す"
        }
    }

    public var basisEn: String {
        switch self {
        case .name, .address, .birthDate:
            return "Recipients often need this to verify identity. Hide it only when the recipient does not require it."
        case .postalCode:
            return "Part of the address. If you hide the address, hide this too, because it reveals the area."
        case .phone, .email:
            return "Contact details are often not needed for identity verification. Hiding them is safer unless the recipient asks for them."
        case .code:
            return "This may be a customer, account, or certificate number. Hiding it is safer unless the recipient asks for it."
        case .date:
            return "Recipients often check issue and expiry dates. Hide them only when the recipient does not require them."
        }
    }

    /// 提出先が本人確認に使うことの多い項目か（2 種類以上を塗ると確認画面で注意を出す）。
    public var isIdentityField: Bool { self == .name || self == .address || self == .birthDate }
}
