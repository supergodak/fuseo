using System.Globalization;
using System.Resources;

namespace Fuseo.App.Properties;

/// <summary>
/// UI 文言の入口（Properties/Strings.resx）。XAML からは {x:Static p:Strings.Key} で参照する。
/// Visual Studio の自動生成に頼らず手で持つ（dotnet CLI だけでビルドするため）。キーは resx と 1 対 1（StringsTests で検査）。
/// </summary>
public static class Strings
{
    private static readonly ResourceManager Manager = new("Fuseo.App.Properties.Strings", typeof(Strings).Assembly);

    /// <summary>
    /// 表示言語のカルチャ（起動時に Configuration.UiLanguage.Resolve の結果を入れる）。
    /// null なら日本語（ニュートラル）。OS の UI 言語に暗黙に引きずられないよう、null のときは InvariantCulture で引く
    /// （英語 OS でテストしても日本語の文言・<see cref="IsEnglish"/>=false で一致する）。
    /// </summary>
    public static CultureInfo? Culture { get; set; }

    /// <summary>英語 UI か（プリセットの *En 項目を使うか）。<see cref="Culture"/> と必ず一致させる。</summary>
    public static bool IsEnglish => IsEnglishCulture(Culture);

    public static bool IsEnglishCulture(CultureInfo? culture) => culture?.TwoLetterISOLanguageName == "en";

    /// <summary>日付・数値の書式に使うカルチャ（表示言語と同じ）。</summary>
    public static CultureInfo FormatCulture => Culture ?? CultureInfo.GetCultureInfo("ja-JP");

    public static string Get(string key) => Get(key, Culture);

    /// <summary>カルチャを指定して引く（テスト・言語を明示したい箇所用。グローバルの <see cref="Culture"/> を変えない）。</summary>
    public static string Get(string key, CultureInfo? culture) =>
        Manager.GetString(key, culture ?? CultureInfo.InvariantCulture)
        ?? throw new MissingManifestResourceException($"文言が無い: {key}");

    public static string AppTitle => Get(nameof(AppTitle));
    public static string Ok => Get(nameof(Ok));
    public static string Cancel => Get(nameof(Cancel));
    public static string UnexpectedError => Get(nameof(UnexpectedError));
    public static string OpenFiles => Get(nameof(OpenFiles));
    public static string OpenFilesTip => Get(nameof(OpenFilesTip));
    public static string ToolLabel => Get(nameof(ToolLabel));
    public static string ToolSelect => Get(nameof(ToolSelect));
    public static string ToolSelectTip => Get(nameof(ToolSelectTip));
    public static string ToolRect => Get(nameof(ToolRect));
    public static string ToolRectTip => Get(nameof(ToolRectTip));
    public static string ToolBrush => Get(nameof(ToolBrush));
    public static string ToolBrushTip => Get(nameof(ToolBrushTip));
    public static string BrushSizeLabel => Get(nameof(BrushSizeLabel));
    public static string BrushThin => Get(nameof(BrushThin));
    public static string BrushMedium => Get(nameof(BrushMedium));
    public static string BrushThick => Get(nameof(BrushThick));
    public static string Undo => Get(nameof(Undo));
    public static string UndoTip => Get(nameof(UndoTip));
    public static string Redo => Get(nameof(Redo));
    public static string RedoTip => Get(nameof(RedoTip));
    public static string DeleteSelection => Get(nameof(DeleteSelection));
    public static string DeleteSelectionTip => Get(nameof(DeleteSelectionTip));
    public static string RotateLeft => Get(nameof(RotateLeft));
    public static string RotateLeftTip => Get(nameof(RotateLeftTip));
    public static string RotateRight => Get(nameof(RotateRight));
    public static string RotateRightTip => Get(nameof(RotateRightTip));
    public static string ZoomOut => Get(nameof(ZoomOut));
    public static string ZoomIn => Get(nameof(ZoomIn));
    public static string ZoomFit => Get(nameof(ZoomFit));
    public static string ZoomTip => Get(nameof(ZoomTip));
    public static string ExportButton => Get(nameof(ExportButton));
    public static string EmptyTitle => Get(nameof(EmptyTitle));
    public static string EmptySubtitle => Get(nameof(EmptySubtitle));
    public static string PagesHeading => Get(nameof(PagesHeading));
    public static string MoveUp => Get(nameof(MoveUp));
    public static string MoveDown => Get(nameof(MoveDown));
    public static string RemovePage => Get(nameof(RemovePage));
    public static string PageTitleImage => Get(nameof(PageTitleImage));
    public static string PageTitlePdf => Get(nameof(PageTitlePdf));
    public static string PageNoMask => Get(nameof(PageNoMask));
    public static string PageMaskCount => Get(nameof(PageMaskCount));
    public static string DocumentTypeLabel => Get(nameof(DocumentTypeLabel));
    public static string ChecklistHeading => Get(nameof(ChecklistHeading));
    public static string ChecklistNote => Get(nameof(ChecklistNote));
    public static string ChecklistManualGuide => Get(nameof(ChecklistManualGuide));
    public static string ChecklistAutoDetect => Get(nameof(ChecklistAutoDetect));
    public static string ChecklistTextDetect => Get(nameof(ChecklistTextDetect));
    public static string ChecklistPositioned => Get(nameof(ChecklistPositioned));
    public static string ChecklistCropForPosition => Get(nameof(ChecklistCropForPosition));
    public static string ChecklistTextThenPosition => Get(nameof(ChecklistTextThenPosition));
    public static string ChecklistTextThenCrop => Get(nameof(ChecklistTextThenCrop));
    public static string CandidatesHeading => Get(nameof(CandidatesHeading));
    public static string CandidatesEmpty => Get(nameof(CandidatesEmpty));
    public static string FoundHeading => Get(nameof(FoundHeading));
    public static string FoundGuide => Get(nameof(FoundGuide));
    public static string FoundCount => Get(nameof(FoundCount));
    public static string FoundExpandName => Get(nameof(FoundExpandName));
    public static string FoundNotice => Get(nameof(FoundNotice));
    public static string FoundIdentityWarning => Get(nameof(FoundIdentityWarning));
    public static string BannerClose => Get(nameof(BannerClose));
    public static string StatusImporting => Get(nameof(StatusImporting));
    public static string StatusImported => Get(nameof(StatusImported));
    public static string StatusDetecting => Get(nameof(StatusDetecting));
    public static string StatusDetectFailed => Get(nameof(StatusDetectFailed));
    public static string StatusExportedOne => Get(nameof(StatusExportedOne));
    public static string StatusExportedMany => Get(nameof(StatusExportedMany));
    public static string OpenFilesTitle => Get(nameof(OpenFilesTitle));
    public static string OpenFilesFilter => Get(nameof(OpenFilesFilter));
    public static string ImportErrorTitle => Get(nameof(ImportErrorTitle));
    public static string ImportErrorNotSupported => Get(nameof(ImportErrorNotSupported));
    public static string ImportErrorNotFound => Get(nameof(ImportErrorNotFound));
    public static string ImportErrorUnreadable => Get(nameof(ImportErrorUnreadable));
    public static string ImportErrorGeneric => Get(nameof(ImportErrorGeneric));
    public static string ImportErrorPageLimit => Get(nameof(ImportErrorPageLimit));
    public static string TempSourcePdfUnsupported => Get(nameof(TempSourcePdfUnsupported));
    public static string PasswordTitle => Get(nameof(PasswordTitle));
    public static string PasswordMessage => Get(nameof(PasswordMessage));
    public static string PasswordRetryMessage => Get(nameof(PasswordRetryMessage));
    public static string PasswordNote => Get(nameof(PasswordNote));
    public static string ExportTitle => Get(nameof(ExportTitle));
    public static string ExportFormatLabel => Get(nameof(ExportFormatLabel));
    public static string ExportPdfNote => Get(nameof(ExportPdfNote));
    public static string ExportSeparateFilesNote => Get(nameof(ExportSeparateFilesNote));
    public static string ExportPreviewHeading => Get(nameof(ExportPreviewHeading));
    public static string ExportPreviewNote => Get(nameof(ExportPreviewNote));
    public static string ExportSummary => Get(nameof(ExportSummary));
    public static string PreviewPageTitle => Get(nameof(PreviewPageTitle));
    public static string ExportPreparing => Get(nameof(ExportPreparing));
    public static string ExportZeroMaskWarning => Get(nameof(ExportZeroMaskWarning));
    public static string ExportSave => Get(nameof(ExportSave));
    public static string ExportSaveWithoutMask => Get(nameof(ExportSaveWithoutMask));
    public static string ExportSaving => Get(nameof(ExportSaving));
    public static string ExportErrorTitle => Get(nameof(ExportErrorTitle));
    public static string ExportPrepareFailed => Get(nameof(ExportPrepareFailed));
    public static string ExportFailed => Get(nameof(ExportFailed));
    public static string ExportOverwriteTitle => Get(nameof(ExportOverwriteTitle));
    public static string ExportOverwriteMessage => Get(nameof(ExportOverwriteMessage));
    public static string SaveDialogTitle => Get(nameof(SaveDialogTitle));
    public static string SaveFilterPdf => Get(nameof(SaveFilterPdf));
    public static string SaveFilterJpeg => Get(nameof(SaveFilterJpeg));
    public static string SaveFilterPng => Get(nameof(SaveFilterPng));
    public static string DefaultExportBaseName => Get(nameof(DefaultExportBaseName));
    public static string NewDocument => Get(nameof(NewDocument));
    public static string NewDocumentTip => Get(nameof(NewDocumentTip));
    public static string WorkTitleMany => Get(nameof(WorkTitleMany));
    public static string LibraryHeading => Get(nameof(LibraryHeading));
    public static string LibraryStorageNote => Get(nameof(LibraryStorageNote));
    public static string LibraryOpen => Get(nameof(LibraryOpen));
    public static string LibraryOpenTip => Get(nameof(LibraryOpenTip));
    public static string LibraryDelete => Get(nameof(LibraryDelete));
    public static string LibraryDeleteAll => Get(nameof(LibraryDeleteAll));
    public static string LibraryUpdated => Get(nameof(LibraryUpdated));
    public static string LibraryPageCount => Get(nameof(LibraryPageCount));
    public static string LibraryStatusInProgress => Get(nameof(LibraryStatusInProgress));
    public static string LibraryStatusExported => Get(nameof(LibraryStatusExported));
    public static string LibraryUnreadable => Get(nameof(LibraryUnreadable));
    public static string LibraryUnreadableNote => Get(nameof(LibraryUnreadableNote));
    public static string LibraryDeleteTitle => Get(nameof(LibraryDeleteTitle));
    public static string LibraryDeleteMessage => Get(nameof(LibraryDeleteMessage));
    public static string LibraryDeleteAllTitle => Get(nameof(LibraryDeleteAllTitle));
    public static string LibraryDeleteAllMessage => Get(nameof(LibraryDeleteAllMessage));
    public static string LibraryDeleteFailedTitle => Get(nameof(LibraryDeleteFailedTitle));
    public static string LibraryDeleteFailed => Get(nameof(LibraryDeleteFailed));
    public static string LibraryOpenFailedTitle => Get(nameof(LibraryOpenFailedTitle));
    public static string LibraryOpenFailed => Get(nameof(LibraryOpenFailed));
    public static string StatusWorkOpened => Get(nameof(StatusWorkOpened));
    public static string StatusSaveFailed => Get(nameof(StatusSaveFailed));
    public static string StatusLibraryFailed => Get(nameof(StatusLibraryFailed));
    public static string Settings => Get(nameof(Settings));
    public static string SettingsTip => Get(nameof(SettingsTip));
    public static string About => Get(nameof(About));
    public static string AboutTip => Get(nameof(AboutTip));
    public static string Close => Get(nameof(Close));
    public static string SettingsTitle => Get(nameof(SettingsTitle));
    public static string SettingsLanguageLabel => Get(nameof(SettingsLanguageLabel));
    public static string SettingsLanguageAuto => Get(nameof(SettingsLanguageAuto));
    public static string SettingsLanguageJapanese => Get(nameof(SettingsLanguageJapanese));
    public static string SettingsLanguageEnglish => Get(nameof(SettingsLanguageEnglish));
    public static string SettingsRestartNote => Get(nameof(SettingsRestartNote));
    public static string SettingsSaveFailed => Get(nameof(SettingsSaveFailed));
    public static string SettingsStorageHeading => Get(nameof(SettingsStorageHeading));
    public static string SettingsStorageNote => Get(nameof(SettingsStorageNote));
    public static string SettingsOpenFolder => Get(nameof(SettingsOpenFolder));
    public static string SettingsOpenFolderFailed => Get(nameof(SettingsOpenFolderFailed));
    public static string SettingsDeleteHeading => Get(nameof(SettingsDeleteHeading));
    public static string SettingsDeleteAll => Get(nameof(SettingsDeleteAll));
    public static string SettingsDeleteAllNote => Get(nameof(SettingsDeleteAllNote));
    public static string SettingsDeleteAllBlocked => Get(nameof(SettingsDeleteAllBlocked));
    public static string SettingsNoWorks => Get(nameof(SettingsNoWorks));
    public static string SettingsWorkCount => Get(nameof(SettingsWorkCount));
    public static string AboutTitle => Get(nameof(AboutTitle));
    public static string AboutVersion => Get(nameof(AboutVersion));
    public static string AboutCopyright => Get(nameof(AboutCopyright));
    public static string AboutNoNetwork => Get(nameof(AboutNoNetwork));
    public static string AboutWebsite => Get(nameof(AboutWebsite));
    public static string AboutSourceCode => Get(nameof(AboutSourceCode));
    public static string AboutCopy => Get(nameof(AboutCopy));
    public static string AboutCopied => Get(nameof(AboutCopied));
    public static string AboutUrlNote => Get(nameof(AboutUrlNote));
    public static string AboutLicenseHeading => Get(nameof(AboutLicenseHeading));
    public static string AboutThirdPartyHeading => Get(nameof(AboutThirdPartyHeading));
    public static string ClosingSaving => Get(nameof(ClosingSaving));
    public static string ImportErrorPageLimitFile => Get(nameof(ImportErrorPageLimitFile));
    public static string ImportErrorHeic => Get(nameof(ImportErrorHeic));
    public static string ImportErrorUnreadableFile => Get(nameof(ImportErrorUnreadableFile));
    public static string ImportErrorUnsupportedFile => Get(nameof(ImportErrorUnsupportedFile));
    public static string ImportErrorFileGeneric => Get(nameof(ImportErrorFileGeneric));
    public static string Crop => Get(nameof(Crop));
    public static string CropTip => Get(nameof(CropTip));
    public static string CropTitle => Get(nameof(CropTitle));
    public static string CropInstruction => Get(nameof(CropInstruction));
    public static string CropFull => Get(nameof(CropFull));
    public static string CropApply => Get(nameof(CropApply));
    public static string CropInvalid => Get(nameof(CropInvalid));
    public static string CropConfirmTitle => Get(nameof(CropConfirmTitle));
    public static string CropConfirmMessage => Get(nameof(CropConfirmMessage));
    public static string CropErrorTitle => Get(nameof(CropErrorTitle));
    public static string StatusCropping => Get(nameof(StatusCropping));
    public static string StatusCropped => Get(nameof(StatusCropped));
    public static string StatusCropCleared => Get(nameof(StatusCropCleared));
    public static string StatusCropDetectFailed => Get(nameof(StatusCropDetectFailed));

    // ---- W9-3: 文字認識・自動判定 ----
    public static string AutoTypeBadge => Get(nameof(AutoTypeBadge));
    public static string AutoTypeBadgeTip => Get(nameof(AutoTypeBadgeTip));
    public static string OcrUnavailableNotice => Get(nameof(OcrUnavailableNotice));
    public static string CropHint => Get(nameof(CropHint));
    public static string RereadText => Get(nameof(RereadText));
    public static string RereadTextTip => Get(nameof(RereadTextTip));
    public static string StatusReadingText => Get(nameof(StatusReadingText));
    public static string StatusReadingTextOnce => Get(nameof(StatusReadingTextOnce));
    public static string StatusRereading => Get(nameof(StatusRereading));
    public static string StatusReread => Get(nameof(StatusReread));
    public static string StatusRereadFailed => Get(nameof(StatusRereadFailed));

    // ---- W9-4: フォルダ一括処理 ----
    public static string OpenFolder => Get(nameof(OpenFolder));
    public static string OpenFolderTip => Get(nameof(OpenFolderTip));
    public static string OpenFolderTitle => Get(nameof(OpenFolderTitle));
    public static string FolderNoSupportedFiles => Get(nameof(FolderNoSupportedFiles));
    public static string FolderNoSupportedFilesSkipped => Get(nameof(FolderNoSupportedFilesSkipped));
    public static string StatusOpenedAsNewWork => Get(nameof(StatusOpenedAsNewWork));
    public static string StatusSkippedUnsupported => Get(nameof(StatusSkippedUnsupported));
    public static string ViewSingle => Get(nameof(ViewSingle));
    public static string ViewGrid => Get(nameof(ViewGrid));
    public static string ViewTip => Get(nameof(ViewTip));
    public static string GridCellTitle => Get(nameof(GridCellTitle));
    public static string ExportModeLabel => Get(nameof(ExportModeLabel));
    public static string ExportCombine => Get(nameof(ExportCombine));
    public static string ExportSeparate => Get(nameof(ExportSeparate));
    public static string ExportSeparateModeNote => Get(nameof(ExportSeparateModeNote));
    public static string ExportFolderDialogTitle => Get(nameof(ExportFolderDialogTitle));
    public static string ExportZeroMaskDocuments => Get(nameof(ExportZeroMaskDocuments));
    public static string ListSeparator => Get(nameof(ListSeparator));
    public static string ExportSeparateFailed => Get(nameof(ExportSeparateFailed));
    public static string ExportSeparateFailedItem => Get(nameof(ExportSeparateFailedItem));
    public static string ExportSeparateCompleted => Get(nameof(ExportSeparateCompleted));
    public static string ExportOpenSavedFolder => Get(nameof(ExportOpenSavedFolder));
    public static string StatusExportedSeparate => Get(nameof(StatusExportedSeparate));

    // ---- v0.3: 文字入れ ----
    public static string ToolText => Get(nameof(ToolText));
    public static string ToolTextTip => Get(nameof(ToolTextTip));
    public static string TextPanelHeading => Get(nameof(TextPanelHeading));
    public static string TextPanelSelected => Get(nameof(TextPanelSelected));
    public static string TextPanelNext => Get(nameof(TextPanelNext));
    public static string TextFontLabel => Get(nameof(TextFontLabel));
    public static string TextFontGothic => Get(nameof(TextFontGothic));
    public static string TextFontMincho => Get(nameof(TextFontMincho));
    public static string TextSizeLabel => Get(nameof(TextSizeLabel));
    public static string TextStepUp => Get(nameof(TextStepUp));
    public static string TextStepDown => Get(nameof(TextStepDown));
    public static string TextLineSpacingLabel => Get(nameof(TextLineSpacingLabel));
    public static string TextLineSpacingTip => Get(nameof(TextLineSpacingTip));
    public static string TextTimesUnit => Get(nameof(TextTimesUnit));
    public static string TextLetterSpacingLabel => Get(nameof(TextLetterSpacingLabel));
    public static string TextLetterSpacingTip => Get(nameof(TextLetterSpacingTip));
    public static string TextLetterSpacingCellsTip => Get(nameof(TextLetterSpacingCellsTip));
    public static string TextCharUnit => Get(nameof(TextCharUnit));
    public static string TextHAlignLabel => Get(nameof(TextHAlignLabel));
    public static string TextAlignLeft => Get(nameof(TextAlignLeft));
    public static string TextAlignCenter => Get(nameof(TextAlignCenter));
    public static string TextAlignRight => Get(nameof(TextAlignRight));
    public static string TextVAlignLabel => Get(nameof(TextVAlignLabel));
    public static string TextAlignTop => Get(nameof(TextAlignTop));
    public static string TextAlignMiddle => Get(nameof(TextAlignMiddle));
    public static string TextAlignBottom => Get(nameof(TextAlignBottom));
    public static string TextCellsLabel => Get(nameof(TextCellsLabel));
    public static string TextCellsTip => Get(nameof(TextCellsTip));
    public static string TextCellsNote => Get(nameof(TextCellsNote));
    public static string TextColorLabel => Get(nameof(TextColorLabel));
    public static string TextColorCustom => Get(nameof(TextColorCustom));
    public static string TextColorCustomTip => Get(nameof(TextColorCustomTip));
    public static string TextColor_Black => Get(nameof(TextColor_Black));
    public static string TextColor_Blue => Get(nameof(TextColor_Blue));
    public static string TextColor_Red => Get(nameof(TextColor_Red));
    public static string TextColor_Green => Get(nameof(TextColor_Green));
    public static string TextColor_Brown => Get(nameof(TextColor_Brown));
    public static string TextColor_Gray => Get(nameof(TextColor_Gray));
    public static string TextFrameHeading => Get(nameof(TextFrameHeading));
    public static string TextFrameWidth => Get(nameof(TextFrameWidth));
    public static string TextFrameHeight => Get(nameof(TextFrameHeight));
    public static string TextFitToFrame => Get(nameof(TextFitToFrame));
    public static string TextFitToFrameTip => Get(nameof(TextFitToFrameTip));
    public static string TextListHeading => Get(nameof(TextListHeading));
    public static string TextDelete => Get(nameof(TextDelete));
    public static string TextRow => Get(nameof(TextRow));
    public static string TextRowMultiLine => Get(nameof(TextRowMultiLine));
    public static string TextRowEditing => Get(nameof(TextRowEditing));
    public static string TextEditorTip => Get(nameof(TextEditorTip));
    public static string TextEditorName => Get(nameof(TextEditorName));
    public static string RotateTextsConfirmTitle => Get(nameof(RotateTextsConfirmTitle));
    public static string RotateTextsConfirmMessage => Get(nameof(RotateTextsConfirmMessage));
    public static string ExportTextSummary => Get(nameof(ExportTextSummary));
    public static string ExportTextOverflow => Get(nameof(ExportTextOverflow));
    public static string ExportExtrasHeading => Get(nameof(ExportExtrasHeading));
    public static string ExportWatermark => Get(nameof(ExportWatermark));
    public static string ExportWatermarkTextLabel => Get(nameof(ExportWatermarkTextLabel));
    public static string ExportWatermarkAddDate => Get(nameof(ExportWatermarkAddDate));
    public static string ExportWatermarkLayoutLabel => Get(nameof(ExportWatermarkLayoutLabel));
    public static string ExportWatermarkTiled => Get(nameof(ExportWatermarkTiled));
    public static string ExportWatermarkDiagonal => Get(nameof(ExportWatermarkDiagonal));
    public static string ExportWatermarkOpacity => Get(nameof(ExportWatermarkOpacity));
    public static string ExportWatermarkNote => Get(nameof(ExportWatermarkNote));
    public static string ExportWatermarkEmpty => Get(nameof(ExportWatermarkEmpty));
    public static string ExportSizeLimitLabel => Get(nameof(ExportSizeLimitLabel));
    public static string ExportSizeLimitNone => Get(nameof(ExportSizeLimitNone));
    public static string ExportSizeLimitItem => Get(nameof(ExportSizeLimitItem));
    public static string ExportSizeLimitNote => Get(nameof(ExportSizeLimitNote));
    public static string ExportSizeLimitFailed => Get(nameof(ExportSizeLimitFailed));
    public static string ExportPassword => Get(nameof(ExportPassword));
    public static string ExportPasswordLabel => Get(nameof(ExportPasswordLabel));
    public static string ExportPasswordConfirmLabel => Get(nameof(ExportPasswordConfirmLabel));
    public static string ExportPasswordMismatch => Get(nameof(ExportPasswordMismatch));
    public static string ExportPasswordInvalid => Get(nameof(ExportPasswordInvalid));
    public static string ExportPasswordNote => Get(nameof(ExportPasswordNote));
}
