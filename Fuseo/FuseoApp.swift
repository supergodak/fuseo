import SwiftUI
import AppKit
import MaskingCore

/// Fuseo のエントリポイント。単一ウィンドウの書類マスクツール（wp5 §1）。
///
/// 起動フック（wp5 §8）:
/// - `--uitest`             … UIテスト実行の目印（副作用の抑制。本アプリは常駐副作用を持たない）
/// - `--uitest-open-settings` … 設定画面を専用ウィンドウで開く（AppDelegate が提示）
/// - `--uitest-fixture <path>` … 指定画像を起動時に自動ロードして Review まで進める
///
/// 通常起動は `WindowGroup` の主ウィンドウを使う。ただし XCUITest 下では SwiftUI の
/// `WindowGroup` が窓を生成しない既知の制約があるため、UIテスト時のみ AppDelegate が
/// `RootView` を明示的な `NSWindow` に載せて提示する（Tameo の設定ウィンドウ提示と同型）。
@main
struct FuseoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState: AppState
    @State private var settings: SettingsStore
    /// Sparkle 自動更新（UIテスト時は開始しない）。nil = テスト起動。
    @State private var updater: UpdaterController?

    /// テストホストとして起動されたか（副作用の抑制判定に使う）。
    /// 試験用の口（`--uitest` 系の引数・XCTest の環境変数）は **Debug ビルドだけ**で効く。
    /// 配布版（Release）では常に偽で、引数の文字列もバイナリに入らない
    /// （ほかのプログラムが細工した引数で起動し、読み込むファイルや保存先を変えるのを防ぐ・2026-11-15）。
    static var isRunningTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || CommandLine.arguments.contains("--uitest")
        #else
        false
        #endif
    }

    init() {
        // 前回の強制終了・異常終了で残ったページ画像の一時ディレクトリを消す（取り込みが始まる前に）。
        // 同じアプリがもう 1 つ動いているときは、その作業中のディレクトリを消さないよう何もしない。
        if !Self.isRunningTests,
           NSRunningApplication.runningApplications(
               withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").count <= 1 {
            PDFIntake.purgeLeftoverTempPageStores()
        }
        let settings = SettingsStore()
        // 解析サービス（プリセットは Bundle.module から読む）。構築失敗は致命的（プリセット同梱ミス）。
        let analysis: Analyzing
        do {
            analysis = try AnalysisService(tuning: settings.pipelineTuning)
        } catch {
            fatalError("解析サービスの初期化に失敗: \(error)")
        }
        // WP-13: 作業ライブラリ（端末内のみ）。UIテスト時は一時領域に作り、実ユーザーの保存を汚さない。
        let state = AppState(analysis: analysis, settings: settings,
                             library: WorkLibraryLocation.makeLibrary(testing: Self.isRunningTests))
        state.refreshLibrary()
        // 終了時の一時ファイル掃除・自動保存の確定（applicationWillTerminate）のため、通常起動でも参照を渡す。
        AppDelegate.appState = state

        // UIテスト時のみ、AppDelegate が提示するビュー（環境注入済み）を準備する（Debug ビルドだけ）。
        #if DEBUG
        if Self.isRunningTests {
            if CommandLine.arguments.contains("--uitest-open-settings") {
                AppDelegate.settingsContent = AnyView(
                    SettingsView().environment(settings).environment(state))
            } else {
                AppDelegate.mainContent = AnyView(
                    RootView().environment(state).environment(settings)
                )
                // フィクスチャ自動ロードは AppDelegate 提示ウィンドウでも走らせる。
                if let i = CommandLine.arguments.firstIndex(of: "--uitest-fixture"),
                   i + 1 < CommandLine.arguments.count {
                    AppDelegate.fixtureURL = URL(fileURLWithPath: CommandLine.arguments[i + 1])
                    AppDelegate.appState = state
                }
            }
        }
        #endif

        _settings = State(initialValue: settings)
        _appState = State(initialValue: state)
        // 自動更新はテスト時に副作用を止める（Tameo型・--uitest / XCTest 検出）
        _updater = State(initialValue: Self.isRunningTests ? nil : UpdaterController())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(settings)
                .frame(minWidth: 1000, minHeight: 680)
                .task { await bootstrapFixtureIfNeeded() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("アップデートを確認…") { updater?.checkForUpdates() }
                    .disabled(updater == nil)
            }
        }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(appState)      // WP-13「すべての作業を削除」に必要
        }
    }

    /// `--uitest-fixture <path>` が渡されていれば、その画像を1枚ロードして Review まで進める
    /// （通常の WindowGroup 経路。AppDelegate 経路でも別途ロードする）。
    private func bootstrapFixtureIfNeeded() async {
        #if DEBUG
        guard Self.isRunningTests, appState.stage == .empty else { return }
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--uitest-fixture"), i + 1 < args.count else { return }
        // フォルダも受ける（一括処理の検証・スクリーンショット用）。PDF も同経路で展開する。
        let urls = FileIntake.expand([URL(fileURLWithPath: args[i + 1])])
        await appState.importFiles(urls, writer: appState.makeTempPageWriter())
        #endif
    }
}

/// アプリデリゲート。通常起動では何もしない。UIテスト時のみ、設定画面または主画面を
/// 明示的な `NSWindow` に載せて提示する（XCUITest で AX 露出を保証するため）。
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var settingsContent: AnyView?
    static var mainContent: AnyView?
    static var fixtureURL: URL?
    /// AppState への強参照（UIテストのフィクスチャ自動ロードと、終了時の一時ファイル掃除に使う）。
    static var appState: AppState?
    private var uiTestWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let content = Self.settingsContent {
            present(content, title: "Fuseo Settings", size: NSSize(width: 460, height: 360))
            return
        }
        if let content = Self.mainContent {
            present(content, title: "Fuseo", size: NSSize(width: 1000, height: 680))
            // フィクスチャの自動ロード（AppDelegate 提示ウィンドウ経路。フォルダも展開）。
            if let url = Self.fixtureURL, let state = Self.appState {
                Task { @MainActor in
                    await state.importFiles(FileIntake.expand([url]), writer: state.makeTempPageWriter())
                }
            }
        }
    }

    /// 終了時に、デバウンス中の自動保存を確定し（WP-13）、PDF ページ画像の一時ディレクトリを消す
    /// （本人確認書類の像を temp に残さない・WP-10）。順序は保存が先。
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            Self.appState?.flushAutosave()
            Self.appState?.purgePageImageDirectories()
        }
    }

    private func present(_ content: AnyView, title: String, size: NSSize) {
        NSApp.setActivationPolicy(.regular)
        let hosting = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.setContentSize(size)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.center()
        uiTestWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // XCUITest 中に他アプリへフォーカスを奪われても、再活性化のたびに窓を key に戻す
        // （ツールバー等の hittable を安定させるフレーク対策）。
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak window] _ in
            window?.makeKeyAndOrderFront(nil)
        }
    }
}
