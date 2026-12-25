import Foundation

/// アプリの外（ウィジェット・Spotlight・Siri・Web ページ）から開く行き先（2.0, 純ロジック）。
/// 形: `puppywithcafe://cafe/<店のID>`・`puppywithcafe://saved`・`puppywithcafe://search?q=<ひとこと>`
enum AppRoute: Equatable, Sendable {
    case cafe(UUID)
    case saved
    /// ひとことで探す。空なら検索画面を開く
    case search(String)

    static let scheme = "puppywithcafe"
    /// 検索の文の上限（外から渡される値なので長さを限る）
    static let maxQueryLength = 100

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        switch url.host?.lowercased() {
        case "cafe":
            guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            self = .cafe(id)
        case "saved":
            self = .saved
        case "search":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            self = .search(String((items?.first { $0.name == "q" }?.value ?? "").prefix(Self.maxQueryLength)))
        default:
            return nil
        }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .cafe(let id):
            components.host = "cafe"
            components.path = "/" + id.uuidString.lowercased()
        case .saved:
            components.host = "saved"
        case .search(let text):
            components.host = "search"
            components.queryItems = [URLQueryItem(name: "q", value: text)]
        }
        return components.url!
    }
}

/// 外から届いた行き先を画面へ渡す。画面がまだ無いときは `pending` に残り、画面ができてから開く。
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var pending: AppRoute?
}
