using System.Text;
using System.Text.RegularExpressions;
using Fuseo.Core.Geometry;

namespace Fuseo.Core.Analysis;

/// <summary>書類の種類を問わず、文字の形と見出しで見つける項目（docs/field-selection-design.md）。並びは一覧に出す順。</summary>
public enum FieldKind { Name, Address, PostalCode, BirthDate, Phone, Email, Code, Date }

/// <summary>見つかった項目。Box は塗る範囲（余白前・左上原点）。MaskedDescription は一部を伏せた表示。</summary>
public sealed record FoundField(FieldKind Kind, NormRect Box, string MaskedDescription);

/// <summary>
/// OCR から住所・電話番号などを**文字の形と見出しだけ**で探す（Mac 版 TextFieldFinder.swift の写し）。
/// Windows 固有:
/// - Windows OCR は離れた欄（見出しと値）も 1 行にまとめることがあるので、単語の間が大きく空いた所で分けてから判定する。
/// - 数字の並びの中の O/o・I/l/| を 0・1 とみなす（§10.9 の読み違い）。直した文字列は判定だけに使う。
/// 塗る単位は分けたあとのかたまり全体。見つからないことは普通にある（完全さを約束しない）。
/// </summary>
public static class TextFieldFinder
{
    private sealed record Segment(string Text, NormRect Box);

    public static IReadOnlyList<FoundField> Find(IReadOnlyList<OcrItem> ocr, double pageAspect = 1.0)
    {
        var items = ocr.SelectMany(i => Split(i, pageAspect)).Where(s => s.Text.Length > 0).ToList();
        var texts = items.Select(i => i.Text).ToList();
        var kinds = texts.Select(KindByShape).ToArray();
        var labels = texts.Select(Label).ToArray();
        var lines = LineIndices(items);

        for (var l = 0; l < lines.Count; l++)
        {
            var line = lines[l];
            for (var p = 0; p < line.Count; p++)
            {
                var i = line[p];
                if (kinds[i] is null && labels[i] is null) kinds[i] = KindByLeadingLabel(texts[i]);
                if (labels[i] is not { } label) continue;
                int? value = null;
                if (p + 1 < line.Count)
                {
                    var next = line[p + 1];
                    if (labels[next] is null && items[next].Box.X - items[i].Box.Right < 0.35) value = next;
                }
                if (value is null && l + 1 < lines.Count)
                    foreach (var j in lines[l + 1])
                        if (labels[j] is null && IsDirectlyBelow(items[j].Box, items[i].Box)) { value = j; break; }
                if (value is not { } v || !Accepts(texts[v], label)) continue;
                // 形で決まった種類より見出しを優先するのは、日付→生年月日と、番号の種類違いだけ
                if (kinds[v] is null || (label == FieldKind.BirthDate && kinds[v] == FieldKind.Date)
                    || (label == FieldKind.Code && (kinds[v] is FieldKind.Phone or FieldKind.PostalCode)))
                    kinds[v] = label;
            }
        }

        // 住所のすぐ下の行（建物名・部屋番号だけの行）
        for (var l = 0; l + 1 < lines.Count; l++)
            foreach (var i in lines[l].Where(i => kinds[i] == FieldKind.Address))
                foreach (var j in lines[l + 1])
                    if (kinds[j] is null && labels[j] is null && IsDirectlyBelow(items[j].Box, items[i].Box) && LooksLikeBuilding(texts[j]))
                        kinds[j] = FieldKind.Address;

        return lines.SelectMany(l => l).Where(i => kinds[i] is not null)
            .Select(i => new FoundField(kinds[i]!.Value, items[i].Box, Masked(texts[i])))
            .OrderBy(f => f.Kind).ToList();   // OrderBy は安定ソート＝種類の中は上から
    }

    // ---- 行を欄に分ける（Windows 固有） ----

    /// <summary>単語の間が行の高さの 1.2 倍より空いた所で分ける。pageAspect = 画像の幅 ÷ 高さ（正規化座標の縦横をそろえる）。</summary>
    private static IEnumerable<Segment> Split(OcrItem item, double pageAspect)
    {
        var words = item.Words.OrderBy(w => w.Box.X).ToList();
        if (words.Count == 0) { yield return new Segment(Normalize(item.Text), item.Box); yield break; }
        var height = words.Max(w => w.Box.H);
        var run = new List<OcrWord> { words[0] };
        foreach (var w in words.Skip(1))
        {
            if ((w.Box.X - run.Max(r => r.Box.Right)) * pageAspect > 1.2 * height) { yield return Make(run); run = []; }
            run.Add(w);
        }
        yield return Make(run);

        static Segment Make(List<OcrWord> run)
        {
            var i = OcrItem.FromWords(run);
            return new Segment(Normalize(i.Text), i.Box);
        }
    }

    // ---- 形 ----

    private static bool Has(string s, string pattern) => Regex.IsMatch(s, pattern, RegexOptions.CultureInvariant);

    private const string Han = @"\u3400-\u4DBF\u4E00-\u9FFF々";
    private const string Kanji = "[" + Han + "ぁ-んァ-ヶー]";
    private const string Prefecture = "(東京都|北海道|京都府|大阪府|神奈川県|和歌山県|鹿児島県|[" + Han + "]{2}県)";

    /// <summary>NFKC・空白除去・数字の並びの O/I/l/| の読み違いと横棒をそろえる。</summary>
    internal static string Normalize(string s)
    {
        var sb = new StringBuilder();
        foreach (var c in s.Normalize(NormalizationForm.FormKC)) if (!char.IsWhiteSpace(c)) sb.Append(c);
        var t = Regex.Replace(sb.ToString(), "(?<=[0-9A-ZolI|)])[‐‑‒–—―−ー一・](?=[0-9A-ZolI|(])", "-");
        // 「〒」の後ろの 7 文字は数字と決まっている（「〒1OO-OOO1」）
        t = Regex.Replace(t, "(?<=〒)[0-9OoIl|]{3}-?[0-9OoIl|]{4}(?![0-9A-Za-z])", m => OcrText.FixConfusables(m.Value));
        // 数字・O/o/I/l/|・横棒・かっこだけの並びに、数字が 3 つ以上あり読み違いより多いときだけ直す
        return Regex.Replace(t, @"[0-9OoIl|()-]{4,}", m =>
            m.Value.Count(char.IsAsciiDigit) is var d && d >= 3 && d > m.Value.Count(c => c is 'O' or 'o' or 'I' or 'l' or '|')
                ? OcrText.FixConfusables(m.Value) : m.Value);
    }

    internal static FieldKind? KindByShape(string s)
    {
        if (Has(s, @"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z0-9.]+")) return FieldKind.Email;
        if (IsAddress(s)) return FieldKind.Address;
        if (Has(s, @"((明治|大正|昭和|平成|令和)([0-9]{1,2}|元)|[0-9]{4})年.{1,3}月.{1,3}日")   // 月日は「川月」「4月]日」と読み違えるので字を問わない
            || Has(s, @"(?<![0-9-])(19|20)[0-9]{2}([/.-])[0-9]{1,2}\2[0-9]{1,2}(?![0-9-])"))
            return Has(s, "日生|生年月日|生まれ") ? FieldKind.BirthDate : FieldKind.Date;
        // 「〒」は「T」「丁」と読み違える。後ろの 4 桁の 1 つが横棒になることもある
        if (Has(s, "〒[0-9]{3}-?[0-9]{4}(?![0-9])") || Has(s, "^[〒T丁]?[0-9]{3}-[0-9-]{4}$")) return FieldKind.PostalCode;
        if (IsPhone(s)) return FieldKind.Phone;
        return IsCode(s) ? FieldKind.Code : null;
    }

    private static bool IsAddress(string s)
    {
        if (s.Length > 80) return false;
        if (Has(s, Prefecture + Kanji + "{0,8}[市区町村郡]")) return true;
        if (Has(s, "[市区町村郡]" + Kanji + "{0,12}[0-9]{1,4}(丁目|番|号|-[0-9]|$)") && !Has(s, "区分|市場|第[0-9]")) return true;
        return Has(s, "[0-9]+丁目|[0-9]+番地|[0-9]+番[0-9]+号");
    }

    private static bool IsPhone(string s)
    {
        var m = Regex.Match(s, @"(?<![0-9-])\(?0[0-9]{1,4}[-()]{1,2}[0-9]{1,4}[-)][0-9]{3,4}(?![0-9-])|(?<![0-9-])0[5789]0[0-9]{8}(?![0-9-])");
        if (Has(s, "(?<![0-9-])0-[0-9]{2}-[0-9]{3}-[0-9]{3}(?![0-9-])")) return true;   // 「0120」の 1 が横棒
        return m.Success && m.Value.Count(char.IsAsciiDigit) is (10 or 11);
    }

    private static bool IsCode(string s)
    {
        // 数字だけの長い連続（カンマ区切りの金額は連続にならない）。「円」が続くものは金額
        if (Has(s, "(?<![0-9,.])[0-9]{7,}(?![0-9円])")) return true;
        foreach (Match m in Regex.Matches(s, "[A-Z0-9]+(-[A-Z0-9]+)*"))
        {
            var digits = m.Value.Count(char.IsAsciiDigit);
            if (digits < 4) continue;
            if ((m.Value.Any(char.IsAsciiLetter) && m.Length >= 8) || (m.Value.Contains('-') && digits >= 7)) return true;
        }
        return false;
    }

    private static bool LooksLikeBuilding(string s) => s.Length <= 40
        && Has(s, "マンション|ハイツ|コーポ|アパート|ビル|荘|レジデンス|ハイム|メゾン|タワー|団地|号室|号棟|[0-9]階|[0-9]+F|[0-9]{3,4}$");

    // ---- 見出し ----

    private static readonly (FieldKind Kind, string Words)[] LabelWords =
    [
        (FieldKind.Name, "(お)?(氏名|名前|なまえ)|フリガナ|ふりがな|カナ氏名|氏名カナ|契約者名|(ご)?契約者(氏名|名)|申込者(氏名)?|世帯主(氏名)?|被保険者(氏名|名)"),
        (FieldKind.BirthDate, "生年月日|生年"),
        (FieldKind.Address, "(ご|現)?住所|住居地|所在地|(ご)?使用場所|本籍(地)?|送付先"),
        (FieldKind.PostalCode, "郵便番号|〒"),
        (FieldKind.Phone, "(ご)?(電話|自宅|携帯)(電話)?(番号)?|TEL|Tel|連絡先"),
        (FieldKind.Email, "(E-?)?(メ[ー-]ル|mail|MAIL)(アドレス)?|e-mail"),
        (FieldKind.Code, "[" + Han + "]{0,8}(お客(様|さま))?[" + Han + "]{0,8}(番号|記号|コ[ー-]ド)|ID|No\\.?"),
    ];
    private const string LabelTail = @"[::()【】\[\]*※]*";

    /// <summary>かたまりの全体が見出しか。</summary>
    internal static FieldKind? Label(string s)
    {
        if (s.Length > 16) return null;
        foreach (var (kind, words) in LabelWords)
            if (Has(s, $"^{LabelTail}({words}){LabelTail}$")) return kind;
        return null;
    }

    /// <summary>見出しで始まり、値が続くかたまり。または敬称で終わる宛名。</summary>
    internal static FieldKind? KindByLeadingLabel(string s)
    {
        if (s.Length > 40) return null;
        if (Has(s, "^(氏名|お名前):?.{2,}") && !Has(s, "^(氏名|お名前):?(を|が|に|の|は|と|・|、|及び|または|又は|変更|欄)")) return FieldKind.Name;
        if (Has(s, "^.{2,20}(様|殿)$") && !Has(s, "(客|皆|貴|奥|同|各)(様|殿)$|様式|仕様")) return FieldKind.Name;
        return null;
    }

    /// <summary>見出しの右・下の文字を、その項目の値とみなしてよいか。</summary>
    private static bool Accepts(string s, FieldKind kind)
    {
        var digits = s.Count(char.IsAsciiDigit);
        return kind switch
        {
            FieldKind.Name => s.Length is >= 2 and <= 30 && digits == 0,
            FieldKind.Address => s.Length is >= 4 and <= 80,
            FieldKind.BirthDate => digits >= 3 && Has(s, "[年/.-]"),
            FieldKind.PostalCode => digits == 7,
            FieldKind.Phone => digits is 10 or 11,
            FieldKind.Email => s.Contains('@'),
            FieldKind.Code => digits >= 3 && !Has(s, "円|年|月"),
            _ => false,
        };
    }

    // ---- 並び ----

    private static List<List<int>> LineIndices(List<Segment> items)
    {
        var lines = new List<List<int>>();
        foreach (var i in Enumerable.Range(0, items.Count).OrderBy(i => items[i].Box.Y + items[i].Box.H / 2))
        {
            if (lines.Count > 0 && IsSameLine(items[lines[^1][^1]].Box, items[i].Box)) lines[^1].Add(i);
            else lines.Add([i]);
        }
        return lines.Select(l => l.OrderBy(i => items[i].Box.X).ToList()).ToList();
    }

    private static bool IsSameLine(NormRect a, NormRect b) => FieldDetector.IsSameLine(a, b, PipelineTuning.Default);

    /// <summary>Windows OCR の枠は文字ぎりぎりで Mac より低いので、行間の許容は 2 倍（Mac は 1.5 倍）。</summary>
    private static bool IsDirectlyBelow(NormRect b, NormRect a) =>
        Math.Abs(a.X - b.X) < 0.05 && b.Y - a.Bottom < 2.0 * Math.Max(a.H, b.H);

    /// <summary>一部を伏せた表示。先頭 2 文字だけ残す（番号は末尾 2 桁も）。</summary>
    internal static string Masked(string s)
    {
        if (s.Length <= 4) return s[..Math.Min(1, s.Length)] + "***";
        return s[..2] + "***" + (char.IsAsciiDigit(s[^1]) && s.Length > 6 ? s[^2..] : "");
    }
}
