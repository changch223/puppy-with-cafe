import CoreSpotlight
import SwiftUI

@main
struct DokoWanCafeApp: App {
    @StateObject private var dependencies = AppDependencies()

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
