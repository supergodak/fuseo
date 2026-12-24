using Fuseo.App.Library;
using Fuseo.App.State;
using Fuseo.App.ViewModels;
using Fuseo.Core.Analysis;
using Fuseo.Core.Contracts;
using Fuseo.Core.Export;
using Fuseo.Core.Geometry;
using Fuseo.Core.Imaging;
using Fuseo.Core.Library;
using Fuseo.Core.Model;
using Fuseo.Core.Rendering;
using Xunit;

namespace Fuseo.App.Tests;

/// <summary>「見つかった項目」の選び方（docs/field-selection-design.md）。初期値オフ・読み取った文字は保存しない・文字はすべて架空。</summary>
public class FoundFieldsTests
{
    private sealed class FixedRecognizer(IReadOnlyList<OcrItem> items) : ITextRecognizer
    {
        public Task<IReadOnlyList<OcrItem>> RecognizeAsync(PageBitmap page, CancellationToken ct) => Task.FromResult(items);
    }

    private static OcrItem Item(string text, double x, double y, double w = 0.3)
    {
        var box = new NormRect(x, y, w, 0.02);
        return new OcrItem(text, box, [new OcrWord(text, box)]);
    }

    private static readonly IReadOnlyList<OcrItem> Form =
    [
        Item("氏名", 0.1, 0.1, 0.05), Item("見本 太郎", 0.3, 0.1),
        Item("東京都千代田区見本町1丁目2番3号", 0.3, 0.2), Item("横浜市中区見本町4-5-6", 0.3, 0.4),
        Item("03-0000-0000", 0.3, 0.6),
    ];

    private static MainViewModel Vm(bool english = false) =>
        new(new FakePageSource(), new MaskRasterizer(), new Exporter(), PresetStore.LoadAll(), new FakeDialogs(),
            detector: null, english: english, recognizer: new FixedRecognizer(Form));

    private static async Task<MainViewModel> Imported(bool english = false)
    {
        var vm = Vm(english);
        await vm.ImportAsync(["form.png"]);
        return vm;
    }

    [Fact]
    public async Task StartsOff_GroupedByKind_AndUndoDoesNotRemoveThem()
    {
        var vm = await Imported();
        Assert.Equal(["氏名", "住所", "電話番号"], vm.FoundGroups.Select(g => g.Label));
        Assert.Equal([1, 2, 1], vm.FoundGroups.Select(g => g.Count));
        Assert.All(vm.FoundGroups, g => Assert.False(g.IsOn));
        Assert.Empty(vm.CandidateItems);                      // 従来の候補の一覧には混ぜない
        Assert.False(vm.HasNoCandidates);
        Assert.False(vm.IsCandidatesHeadingVisible);          // 中身のない見出しを出さない
        Assert.Equal([false, true, false], vm.FoundGroups.Select(g => g.HasSeveral));
        Assert.Equal(0, vm.SelectedPage!.State.MaskCount);
        Assert.False(vm.SelectedPage.State.CanUndo);
        Assert.Equal(["Name", "Address", "Phone number"], (await Imported(english: true)).FoundGroups.Select(g => g.Label));
    }

    [Fact]
    public async Task GroupToggle_TurnsOnOnlyThatKind_InOneUndoStep()
    {
        var vm = await Imported();
        var state = vm.SelectedPage!.State;
        vm.FoundGroups[1].IsOn = true;
        Assert.Equal([FieldKind.Address, FieldKind.Address], state.Candidates.Where(c => c.IsOn).Select(c => c.Found!.Value));
        Assert.Equal(2, state.BuildConfirmedMasks().Rects.Count);   // 焼き込みに渡る
        Assert.True(vm.FoundGroups[1].IsOn);
        Assert.True(state.Undo());
        Assert.Equal(0, state.MaskCount);
        Assert.False(state.CanUndo);
    }

    [Fact]
    public async Task ItemToggle_MakesTheGroupPartial_ThenTheGroupTurnsAllOn()
    {
        var vm = await Imported();
        vm.FoundGroups[1].Items[1].IsOn = true;
        Assert.Null(vm.FoundGroups[1].IsOn);
        Assert.Equal(["住所 1", "住所 2"], vm.FoundGroups[1].Items.Select(i => i.Label));
        Assert.Equal(vm.FoundGroups[1].Items[1].Id, vm.Selection!.Value.CandidateId);   // 画像の上でどれか分かる
        vm.FoundGroups[1].IsOn = false;                       // 中間からは、渡る値に関わらず全部オン
        Assert.True(vm.FoundGroups[1].IsOn);
        vm.FoundGroups[1].IsOn = false;
        Assert.False(vm.FoundGroups[1].IsOn);
    }

    [Fact]
    public async Task ClickOnTheImage_TurnsOn_AgainDoesNotTurnOff_DeleteTurnsOff()
    {
        var vm = await Imported();
        var state = vm.SelectedPage!.State;
        var phone = new NormPoint(0.35, 0.61);
        Assert.NotNull(vm.SelectAt(phone));
        Assert.Equal(1, state.ActiveCandidateCount);
        Assert.True(vm.FoundGroups[2].IsExpanded);
        vm.SelectAt(phone);
        Assert.Equal(1, state.ActiveCandidateCount);
        vm.DeleteSelectionCommand.Execute(null);
        Assert.Equal(0, state.ActiveCandidateCount);
        Assert.Equal(3, vm.FoundGroups.Count);                // 一覧には残る
    }

    [Fact]
    public async Task ClickWithTheRectTool_TurnsOnOnlyWhenItHitsAnOffField()
    {
        var vm = await Imported();
        Assert.False(vm.TurnOnFoundAt(new NormPoint(0.05, 0.9)));
        Assert.True(vm.TurnOnFoundAt(new NormPoint(0.35, 0.61)));
        Assert.Equal(1, vm.SelectedPage!.State.ActiveCandidateCount);
        Assert.False(vm.TurnOnFoundAt(new NormPoint(0.35, 0.61)));   // もうオン
    }

    [Fact]
    public async Task IdentityWarning_NeedsTwoKinds()
    {
        var vm = await Imported();
        vm.FoundGroups[1].IsOn = true;
        Assert.False(vm.HidesSeveralIdentityFields);          // 住所 2 件は 1 種類
        vm.FoundGroups[2].IsOn = true;
        Assert.False(vm.HidesSeveralIdentityFields);
        vm.FoundGroups[0].IsOn = true;
        Assert.True(vm.HidesSeveralIdentityFields);
    }

    [Fact]
    public async Task Rotation_KeepsFoundFieldsAndTheirState()
    {
        var vm = await Imported();
        vm.FoundGroups[2].IsOn = true;
        var state = vm.SelectedPage!.State;
        var before = state.Candidates.Single(c => c.IsOn);
        state.RotateClockwise();
        var after = state.Candidates.Single(c => c.IsOn);
        Assert.Equal(FieldKind.Phone, after.Found);
        Assert.Equal(QuarterTurn.Rotate(before.Box, 1).X, after.Box.X, 12);
    }

    [Fact]
    public async Task Save_UsesVersion3OnlyWithFoundFields_RoundTrips_AndStoresNoText()
    {
        var vm = await Imported();
        vm.FoundGroups[2].IsOn = true;
        var state = vm.SelectedPage!.State;
        WorkDocument Doc(PageState s) => WorkMapper.Capture(
            Guid.NewGuid(), "a", DateTimeOffset.UnixEpoch, DateTimeOffset.UnixEpoch, WorkStatus.InProgress, null, [s]).Document;
        var json = WorkDocumentJson.Serialize(Doc(state));
        Assert.Contains("\"schemaVersion\": \"fuseo-win/3\"", json);
        Assert.Contains("\"field\": \"phone\"", json);
        foreach (var text in new[] { "見本", "太郎", "東京", "横浜", "03-", "0000-0000" }) Assert.DoesNotContain(text, json);
        Assert.Equal(state.Candidates, WorkDocumentJson.Parse(json).Pages[0].Candidates);

        state.ReplaceCandidates([]);
        Assert.Contains("\"schemaVersion\": \"fuseo-win/1\"", WorkDocumentJson.Serialize(Doc(state)));
        Assert.Throws<WorkDocumentFormatException>(() => WorkDocumentJson.Parse(json.Replace("\"field\": \"phone\"", "\"field\": \"unknown\"")));
        Assert.Throws<WorkDocumentFormatException>(() => WorkDocumentJson.Parse(json.Replace("\"kind\": \"found\"", "\"kind\": \"fixedRegion\"")));
    }

    [Fact]
    public void FieldAlreadyCoveredByACandidate_IsNotListedTwice()
    {
        var number = Enumerable.Range(0, 10).Select(c => "01234567890" + c).First(Checkdigits.IsValidMyNumber);
        var preset = PresetStore.LoadAll().Single(p => p.DocumentType == DocumentType.Generic);
        var found = CandidateBuilder.Build(preset, new PageFindings(0, [Item(number, 0.1, 0.3), Item("03-0000-0000", 0.1, 0.6)], [], []), 0, false);
        Assert.Equal([FieldKind.Phone], found.Where(c => c.Found is not null).Select(c => c.Found!.Value));
        Assert.Single(found, c => c.Detector == DetectorId.MyNumber12);
    }
}
