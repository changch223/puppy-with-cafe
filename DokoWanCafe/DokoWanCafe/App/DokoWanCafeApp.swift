import CoreSpotlight
import SwiftUI

@main
struct DokoWanCafeApp: App {
    @StateObject private var dependencies = AppDependencies()

    init() {
        #if DEBUG
        // 画面の確認・撮影用: 起動時の行き先を環境変数で渡す（例 OPEN_ROUTE=puppywithcafe://saved）
        if let raw = ProcessInfo.processInfo.environment["OPEN_ROUTE"], let url = URL(string: raw) {
            AppRouter.shared.pending = AppRoute(url: url)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(dependencies: dependencies)
                .environmentObject(dependencies.ads)
                .onOpenURL { url in
                    if let route = AppRoute(url: url) { AppRouter.shared.pending = route }
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    guard let raw = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                          let id = UUID(uuidString: raw) else { return }
                    AppRouter.shared.pending = .cafe(id)
                }
        }
    }
}
