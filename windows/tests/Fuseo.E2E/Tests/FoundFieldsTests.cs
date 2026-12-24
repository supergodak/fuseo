using System.Windows.Automation;
using Fuseo.Core.Library;
using Fuseo.Core.Model;
using Fuseo.E2E.Driver;
using Xunit;
using Xunit.Abstractions;

namespace Fuseo.E2E.Tests;

/// <summary>
/// 「見つかった項目」（docs/field-selection-design.md）: 本物の文字認識で申込書ふうの合成ページを読み、最初はすべてオフ →
/// 種類ごと・1 件ずつ・画像の枠のクリックで選ぶ → 書き出した画像で選んだ所だけが黒い → 開き直して同じ。文字はすべて架空。
/// </summary>
public class FoundFieldsTests(ITestOutputHelper output) : E2ETest(output)
{
    private static SynthCards.Card Form() => SynthCards.Render(
    [
        new("title", "利用申込書", 650, 80, 60),
        new("nameLabel", "氏名", 120, 260, 40), new("name", "見本 太郎", 500, 260, 40),
        new("addressLabel", "住所", 120, 380, 40), new("address", "東京都千代田区見本町2丁目3番4号", 500, 380, 40),
        new("phoneLabel", "電話番号", 120, 500, 40), new("phone", "03-2345-6789", 500, 500, 40),
        new("mobileLabel", "携帯", 120, 620, 40), new("mobile", "090-2345-6789", 500, 620, 40),
        new("note", "ご利用金額 24,500円", 120, 800, 40),
    ], 1654, 1169);

    private static AutomationElement Toggle(FuseoApp app, string kind) =>
        Wait.For(() => app.Main.Find($"found.{kind}.toggle") is { } t && t.IsShown() ? t : null, $"見つかった項目に {kind} が出る");

    [Fact]
    public void ChooseByKind_ByItem_AndByClick_PaintsOnlyChosen_SurvivesReopen() => Run(s =>
    {
        var form = Form();
        var app = s.Launch();
        app.Import(1, Synth.WritePng(s.InPath("form.png"), form.Bitmap));

        // 最初はすべてオフ
        foreach (var kind in new[] { "Name", "Address", "Phone" }) Assert.False(Toggle(app, kind).IsOn(), $"{kind} が最初からオン");
        app.WaitMaskCount(0);
        Assert.False(app.Button("main.undo").IsEnabled(), "取り込み時の検出が元に戻す対象になっている");

        // 種類でまとめて
        Toggle(app, "Address").Click();
        app.WaitMaskCount(1);
        Assert.False(app.Main.Find("found.identityWarning").IsShown(), "1 種類で注意が出ている");

        // 開いて 1 件だけ
        app.Main.Get("found.Phone.expand").Click();
        var items = Wait.For(() => app.Main.FindAll("found.item.toggle").Where(i => i.IsShown()).ToList() is { Count: 2 } l ? l : null, "電話番号が 2 件");
        Assert.Equal(["電話番号 1", "電話番号 2"], items.Select(i => i.Text()));
        items[0].Click();
        app.WaitMaskCount(2);

        // 画像の枠を押して（2 種類目の本人確認の項目なので注意が出る）
        var n = form.Ink["name"];
        app.ClickOnImage(n.X + n.W / 2, n.Y + n.H / 2);
        app.WaitMaskCount(3);
        Wait.Until(() => app.Main.Find("found.identityWarning").IsShown(), "提出先に確かめる注意が出る");

        var png = s.OutPath("chosen.png");
        app.Export("png", png);
        OutputCheck.AssertClean(png);
        var page = OutputCheck.LoadSingle(png);
        foreach (var key in new[] { "name", "address", "phone" }) OutputCheck.AssertPainted(page, form.Ink[key], key, inset: 0);
        foreach (var key in new[] { "mobile", "note", "nameLabel", "phoneLabel" }) 
            Assert.Equal(OutputCheck.DarkFraction(form.Bitmap, form.Ink[key]), OutputCheck.DarkFraction(page, form.Ink[key]), 0.01);   // 元の画像と同じ（文字の黒さのまま）

        // 保存: 版 3・読み取った文字は入らない
        var doc = Autosave.WaitLatest(s.Data, d => d.Pages[0].Candidates.Count(c => c.IsOn) == 3, "選んだ 3 件の保存");
        Assert.Equal(WorkDocument.SchemaVersionWithFoundFields, doc.SchemaVersion);
        var json = WorkDocumentJson.Serialize(doc);
        foreach (var text in new[] { "太郎", "千代田", "2345-6789" }) Assert.DoesNotContain(text, json);

        // 開き直しても選んだまま
        app.NewDocument();
        app.WaitLibraryCount(1);
        app.LibraryItems()[0].Get("library.item.open").Click();
        app.WaitPageCount(1);
        app.WaitMaskCount(3);
        Assert.True(Toggle(app, "Address").IsOn());
    });
}
