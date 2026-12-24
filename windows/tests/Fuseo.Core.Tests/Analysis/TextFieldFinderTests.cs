using Fuseo.Core.Analysis;
using Fuseo.Core.Geometry;
using Fuseo.Core.Model;
using Xunit;

namespace Fuseo.Core.Tests.Analysis;

/// <summary>書類の種類を問わず、文字の形と見出しで項目を探す（Mac の TextFieldFinderTests の移植＋Windows の読み違い）。文字はすべて架空。</summary>
public class TextFieldFinderTests
{
    private static OcrItem Item(string text, double x = 0.1, double y = 0.5, double w = 0.3)
    {
        var box = new NormRect(x, y, w, 0.02);
        return new OcrItem(text, box, [new OcrWord(text, box)]);
    }
    private static FieldKind? Kind(string text) => TextFieldFinder.Find([Item(text)]).FirstOrDefault()?.Kind;

    [Theory]
    [InlineData("東京都千代田区見本町1丁目2番3号", FieldKind.Address)]
    [InlineData("横浜市中区見本町4-5-6", FieldKind.Address)]
    [InlineData("横浜市中区見本町4・5・6", FieldKind.Address)]
    [InlineData("見本町1丁目2番地", FieldKind.Address)]
    [InlineData("〒100-0001", FieldKind.PostalCode)]
    [InlineData("100-0001", FieldKind.PostalCode)]
    [InlineData("〒100-0001 東京都千代田区見本1-2", FieldKind.Address)]
    [InlineData("03-0000-0000", FieldKind.Phone)]
    [InlineData("(03)0000-0000", FieldKind.Phone)]
    [InlineData("090ー0000ー0000", FieldKind.Phone)]
    [InlineData("09000000000", FieldKind.Phone)]
    [InlineData("お問い合わせ 0120-000-000", FieldKind.Phone)]
    [InlineData("taro@example.com", FieldKind.Email)]
    [InlineData("1985年4月1日", FieldKind.Date)]
    [InlineData("昭和60年4月1日生", FieldKind.BirthDate)]
    [InlineData("令和元年5月1日", FieldKind.Date)]
    [InlineData("2026/12/01", FieldKind.Date)]
    [InlineData("普通 1234567", FieldKind.Code)]
    [InlineData("AB-1234567-89", FieldKind.Code)]
    [InlineData("AB12345678CD", FieldKind.Code)]
    [InlineData("12345-67890-1-23", FieldKind.Code)]
    [InlineData("03-0000-1234-5678-9012-3456", FieldKind.Code)]   // 頭が電話の形でも、続きがあれば番号
    [InlineData("見本 花子 様", FieldKind.Name)]
    [InlineData("氏名 見本 太郎", FieldKind.Name)]
    // Windows OCR の読み違い（fields モードの測定で実際に出たもの）
    [InlineData("〒1 OO-OOO 1", FieldKind.PostalCode)]
    [InlineData("T220-0012", FieldKind.PostalCode)]
    [InlineData("丁220-00ー2", FieldKind.PostalCode)]
    [InlineData("平成30年川月1日", FieldKind.Date)]
    [InlineData("令和8年4月]日から2年間とする。", FieldKind.Date)]
    [InlineData("お間い合わせ0ー20-000-000", FieldKind.Phone)]
    [InlineData("TEL 03-0000-ⅡⅡ", FieldKind.Phone)]
    public void Shapes(string text, FieldKind expected) => Assert.Equal(expected, Kind(text));

    [Theory]
    [InlineData("ご利用金額 1,234,567円(税込)")]
    [InlineData("ご請求金額 8765円")]
    [InlineData("12345678円")]
    [InlineData("規約第12条に基づき、2026年度の申し込みを受け付けます。")]
    [InlineData("お客様")]
    [InlineData("東京都公安委員会")]
    [InlineData("ご使用期間 11月5日〜12月4日")]
    [InlineData("平成24年 4月 見本大学 入学")]
    [InlineData("運転免許証")]
    [InlineData("市区町村長の印")]
    [InlineData("氏名を変更したとき")]
    [InlineData("仕様")]
    [InlineData("MITSUMORI")]
    [InlineData("令和8年度")]
    public void DoesNotPickUpOrdinaryText(string text) => Assert.Null(Kind(text));

    [Fact]
    public void LabelsNameTheValueToTheRightOrBelow()
    {
        var found = TextFieldFinder.Find([
            Item("氏名", 0.1, 0.1, 0.05), Item("見本 太郎", 0.25, 0.1, 0.1),
            Item("生年月日", 0.1, 0.2, 0.08), Item("1985年4月1日", 0.25, 0.2, 0.15),
            Item("発行日", 0.5, 0.2, 0.06), Item("2026年12月1日", 0.6, 0.2, 0.15),
            Item("お名前", 0.1, 0.3, 0.06), Item("見本 花子", 0.1, 0.33, 0.1),
            Item("会員番号", 0.1, 0.5, 0.08), Item("12345", 0.25, 0.5, 0.08),
            Item("お客様番号", 0.1, 0.6, 0.08), Item("100-0001", 0.25, 0.6, 0.08),
        ]);
        Assert.Equal([FieldKind.Name, FieldKind.Name, FieldKind.BirthDate, FieldKind.Code, FieldKind.Code, FieldKind.Date], found.Select(f => f.Kind));
    }

    [Fact]
    public void BuildingLineBelowAddressIsIncluded()
    {
        var found = TextFieldFinder.Find([
            Item("東京都千代田区見本町1丁目2番3号", y: 0.40), Item("見本マンション405号室", y: 0.43),
            Item("見本ビル 101", 0.7, 0.43), Item("以上", y: 0.46),
        ]);
        Assert.Equal([FieldKind.Address, FieldKind.Address], found.Select(f => f.Kind));
        Assert.All(found, f => Assert.Equal(0.1, f.Box.X, 9));   // 離れた列の文字は含めない
    }

    [Fact]
    public void OneOcrLineWithAWideGap_IsSplitIntoLabelAndValue()
    {
        // Windows OCR が見出しと値を 1 行にまとめた形。値だけを塗る範囲にする。
        OcrWord W(string t, double x, double w) => new(t, new NormRect(x, 0.5, w, 0.02));
        var line = OcrItem.FromWords([W("氏", 0.10, 0.02), W("名", 0.12, 0.02), W("見", 0.30, 0.02), W("本", 0.32, 0.02), W("太", 0.35, 0.02), W("郎", 0.37, 0.02)]);
        var f = Assert.Single(TextFieldFinder.Find([line]));
        Assert.Equal(FieldKind.Name, f.Kind);
        Assert.Equal(0.30, f.Box.X, 9);
        Assert.Equal(0.39, f.Box.Right, 9);
    }

    [Fact]
    public void EveryKindHasLabelAndBasisInBothLanguages()
    {
        foreach (var k in Enum.GetValues<FieldKind>())
        {
            Assert.StartsWith("found.", k.RuleId());
            Assert.NotEmpty(k.Basis(false));
            Assert.All(k.Label(true) + k.Basis(true), c => Assert.True(char.IsAscii(c)));
        }
        Assert.Equal("found.postalCode", FieldKind.PostalCode.RuleId());
    }
}
