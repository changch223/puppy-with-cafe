import GoogleMobileAds
import os
import StoreKit
import SwiftUI

/// 広告SDK（AdMob）の起動。出してよいと決まるまで SDK には一切触らない。
///
/// 憲章 原則III に合わせた設定:
/// - 追跡の許可（ATT）は求めない＝広告識別子（IDFA）は使わない
/// - おおよその位置の収集を切る（位置情報の許可があると SDK 13.12 以降は既定で集めるため、必ず切る）
/// - 発行元のファーストパーティIDを切り、利用者に合わせた広告にしない
@MainActor
final class AdsManager: ObservableObject {
    /// 広告枠のID。nil の間は広告枠を出さない
    @Published private(set) var bannerUnitID: String?
    private var didStart = false
    /// 広告の読み込みの記録（端末のログだけ）
    nonisolated static let logger = Logger(subsystem: "com.dokowancafe.app", category: "ads")

    func startIfAllowed() async {
        guard !didStart else { return }
        let environment = ProcessInfo.processInfo.environment
        // テスト実行中と、画面の撮影のとき（ADS_OFF=1）は起動しない
        guard environment["XCTestConfigurationFilePath"] == nil, environment["ADS_OFF"] == nil else { return }

        let info = Bundle.main.infoDictionary ?? [:]
        let ids = AdsPolicy.IDs(
            app: info["GADApplicationIdentifier"] as? String,
            bannerUnit: info["AdMobBannerUnitID"] as? String
        )
        guard let ids else { return }

        #if DEBUG
        let isDebugBuild = true
        // シミュレータはストアの国が日本にならないことがあるので、開発版だけ上書きできる
        let forcedStorefront = environment["ADS_STOREFRONT"]
        #else
        let isDebugBuild = false
        let forcedStorefront: String? = nil
        #endif
        let storefront: String?
        if let forcedStorefront { storefront = forcedStorefront } else { storefront = await Storefront.current?.countryCode }
        guard !didStart, AdsPolicy.isAllowed(
            ids: ids, isDebugBuild: isDebugBuild, storefront: storefront, timeZoneID: TimeZone.current.identifier
        ) else {
            Self.logger.notice("ads not allowed: storefront=\(storefront ?? "nil", privacy: .public)")
            return
        }
        didStart = true

        let configuration = MobileAds.shared.requestConfiguration
        configuration.coarseLocationCollectionEnabled = false
        configuration.setPublisherFirstPartyIDEnabled(false)
        configuration.publisherPrivacyPersonalizationState = .disabled
        configuration.maxAdContentRating = .general
        await withCheckedContinuation { continuation in
            MobileAds.shared.start { _ in continuation.resume() }
        }
        Self.logger.notice("ads started")
        bannerUnitID = ids.bannerUnit
    }

    /// 利用者に合わせない広告だけを頼む
    static func makeRequest() -> Request {
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        return request
    }
}
