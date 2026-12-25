import AppIntents

/// 「犬と入れるカフェを探す」: ひとことを渡すと、その条件で地図を開く（Siri・ショートカット・Spotlight から）
struct FindDogCafeIntent: AppIntent {
    static let title: LocalizedStringResource = "犬と入れるカフェを探す"
    static let description = IntentDescription("場所・日時・席をひとことで伝えると、合うお店を地図に出します。")
    static let openAppWhenRun = true

    @Parameter(title: "どんなお店？", description: "例: 土曜の14時、中目黒でテラス")
    var request: String?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$request) で犬と入れるカフェを探す")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .search(String((request ?? "").prefix(AppRoute.maxQueryLength)))
        return .result()
    }
}

/// 「行きたいお店を開く」
struct OpenSavedCafesIntent: AppIntent {
    static let title: LocalizedStringResource = "行きたいお店を開く"
    static let description = IntentDescription("保存したお店の一覧を開きます。")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .saved
        return .result()
    }
}

struct PuppyWithCafeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindDogCafeIntent(),
            phrases: [
                "\(.applicationName)でカフェを探して",
                "\(.applicationName)で犬と入れるカフェを探して",
                "\(.applicationName)でドッグカフェを探して",
            ],
            shortTitle: "カフェを探す", systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenSavedCafesIntent(),
            phrases: [
                "\(.applicationName)の行きたいお店を開いて",
                "\(.applicationName)の保存したお店を見せて",
            ],
            shortTitle: "行きたいお店", systemImageName: "pawprint"
        )
    }
}
