import GoogleMobileAds
import SwiftUI

/// 広告枠（2.0）。必ず「広告」と書いた枠で囲み、お店の情報と見分けがつくようにする。
/// 置くのは店の詳細のいちばん下と、保存タブの下だけ。地図・一覧・答えのカード・操作ボタンのそばには置かない。
/// 広告が読み込めるまで・出せないときは何も出さない（空の枠を見せない）。
struct AdBannerSection: View {
    @EnvironmentObject private var ads: AdsManager
    @State private var bannerSize: CGSize = .zero
    @State private var width: CGFloat = 0

    var body: some View {
        // 起動を遅くせず、広告枠のない画面だけ使う人には広告の通信を起こさないよう、枠が出るときに初めて SDK を始める
        content
            .background { Color.clear.task { await ads.startIfAllowed() } }
    }

    @ViewBuilder
    private var content: some View {
        if let unitID = ads.bannerUnitID {
            VStack(alignment: .leading, spacing: 4) {
                if bannerSize.height > 0 {
                    Text("広告")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                Color.clear
                    .frame(height: 0)
                    .frame(maxWidth: .infinity)
                    .background(GeometryReader { proxy in
                        Color.clear
                            .onAppear { width = proxy.size.width }
                            .onChange(of: proxy.size.width) { _, new in width = new }
                    })
                if width > 0 {
                    // 広告の表示部は読み込む前から本来の大きさを持たせ（小さいと配信が失敗する）、場所だけは読み込めてから取る
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: bannerSize.height)
                        .overlay(alignment: .top) {
                            AdBanner(unitID: unitID, width: width, size: $bannerSize)
                                .frame(
                                    width: bannerSize.height > 0 ? bannerSize.width : width,
                                    height: bannerSize.height > 0 ? bannerSize.height : AdBanner.maxHeight
                                )
                                .opacity(bannerSize.height > 0 ? 1 : 0)
                                .allowsHitTesting(bannerSize.height > 0)
                                .accessibilityHidden(bannerSize.height == 0)
                        }
                }
            }
            .padding(bannerSize.height > 0 ? 8 : 0)
            .background {
                if bannerSize.height > 0 {
                    RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemGroupedBackground))
                }
            }
            .accessibilityElement(children: .contain)
        } else {
            Color.clear.frame(height: 0)
        }
    }
}

private struct AdBanner: UIViewRepresentable {
    let unitID: String
    let width: CGFloat
    @Binding var size: CGSize

    /// 店の情報より目立たないよう、高さに上限をつける
    static let maxHeight: CGFloat = 100

    func makeCoordinator() -> Coordinator { Coordinator(size: $size) }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: inlineAdaptiveBanner(width: width, maxHeight: Self.maxHeight))
        banner.adUnitID = unitID
        banner.delegate = context.coordinator
        banner.rootViewController = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        banner.load(AdsManager.makeRequest())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {}

    final class Coordinator: NSObject, BannerViewDelegate {
        @Binding var size: CGSize
        init(size: Binding<CGSize>) { _size = size }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            AdsManager.logger.notice("banner loaded \(bannerView.adSize.size.height)")
            size = bannerView.adSize.size
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            AdsManager.logger.notice("banner failed: \(error.localizedDescription, privacy: .public)")
            size = .zero
        }
    }
}
