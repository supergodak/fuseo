using System.Text.Json.Serialization;

namespace Fuseo.Core.Model;

/// <summary>
/// 書類の種類を問わず、文字の形や見出しで見つける項目の種類（docs/field-selection-design.md・Mac 版 FieldKind.swift の写し）。
/// これで見つけた候補は**すべて初期値オフ**。塗るかどうかは利用者が選ぶ。並びは一覧に出す順。
/// </summary>
[JsonConverter(typeof(CamelCaseEnumConverter<FieldKind>))]
public enum FieldKind { Name, Address, PostalCode, BirthDate, Phone, Email, Code, Date }

public static class FieldKindExtensions
{
    /// <summary>候補の ruleID（プリセットのルールと衝突しない接頭辞）。</summary>
    public static string RuleId(this FieldKind k) => "found." + char.ToLowerInvariant(k.ToString()[0]) + k.ToString()[1..];

    /// <summary>提出先が本人確認に使うことの多い項目か（2 種類以上を塗ると注意を出す）。</summary>
    public static bool IsIdentityField(this FieldKind k) => k is FieldKind.Name or FieldKind.Address or FieldKind.BirthDate;

    public static string Label(this FieldKind k, bool english) => k switch
    {
        FieldKind.Name => english ? "Name" : "氏名",
        FieldKind.Address => english ? "Address" : "住所",
        FieldKind.PostalCode => english ? "Postal code" : "郵便番号",
        FieldKind.BirthDate => english ? "Date of birth" : "生年月日",
        FieldKind.Phone => english ? "Phone number" : "電話番号",
        FieldKind.Email => english ? "Email address" : "メールアドレス",
        FieldKind.Code => english ? "Numbers and codes" : "番号・コード",
        FieldKind.Date => english ? "Dates" : "日付",
        _ => throw new ArgumentOutOfRangeException(nameof(k)),
    };

    /// <summary>根拠（全候補に必須）。</summary>
    public static string Basis(this FieldKind k, bool english) => k switch
    {
        FieldKind.Name or FieldKind.Address or FieldKind.BirthDate => english
            ? "Recipients often need this to verify identity. Hide it only when the recipient does not require it."
            : "本人確認で提出先が使うことの多い項目。提出先が不要とする場合だけ隠す",
        FieldKind.PostalCode => english
            ? "Part of the address. If you hide the address, hide this too, because it reveals the area."
            : "住所の一部。住所を隠すときは一緒に隠さないと地域が分かる",
        FieldKind.Phone or FieldKind.Email => english
            ? "Contact details are often not needed for identity verification. Hiding them is safer unless the recipient asks for them."
            : "連絡先は本人確認に使わないことが多い。提出先が求めていなければ隠すのが安全",
        FieldKind.Code => english
            ? "This may be a customer, account, or certificate number. Hiding it is safer unless the recipient asks for it."
            : "お客様番号・口座番号・証書の番号などの可能性がある。提出先が求めていなければ隠すのが安全",
        FieldKind.Date => english
            ? "Recipients often check issue and expiry dates. Hide them only when the recipient does not require them."
            : "発行日や有効期限は提出先が確かめることが多い。提出先が不要とする場合だけ隠す",
        _ => throw new ArgumentOutOfRangeException(nameof(k)),
    };
}
