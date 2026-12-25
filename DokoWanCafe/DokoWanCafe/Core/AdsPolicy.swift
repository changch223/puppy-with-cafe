import Foundation

/// 広告を出してよいかの判定（純ロジック, 憲章 原則III・IV）。
/// - IDが無い・Google のテスト用IDが本番の版に入っている、のどちらでも出さない
/// - 日本の App Store の利用者が日本にいるときだけ出す。同意画面が要る地域（EEA・英国など）では広告SDKを起動しない
enum AdsPolicy {
    /// Google が公開しているテスト用の発行元ID
    static let testPublisher = "ca-app-pub-3940256099942544"

    struct IDs: Equatable, Sendable {
        let app: String
        let bannerUnit: String

        /// 形が正しいIDの組だけを受け取る（空・設定し忘れ・取り違えは nil）
        init?(app: String?, bannerUnit: String?) {
            guard let app, let bannerUnit,
                  app.range(of: #"^ca-app-pub-[0-9]{16}~[0-9]{10}$"#, options: .regularExpression) != nil,
                  bannerUnit.range(of: #"^ca-app-pub-[0-9]{16}/[0-9]{10}$"#, options: .regularExpression) != nil
            else { return nil }
            self.app = app
            self.bannerUnit = bannerUnit
        }

        var isTest: Bool { app.hasPrefix(AdsPolicy.testPublisher) || bannerUnit.hasPrefix(AdsPolicy.testPublisher) }
    }

    static func isAllowed(ids: IDs?, isDebugBuild: Bool, storefront: String?, timeZoneID: String) -> Bool {
        guard let ids, isDebugBuild || !ids.isTest else { return false }
        return storefront == "JPN" && timeZoneID == "Asia/Tokyo"
    }
}
