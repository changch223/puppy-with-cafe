import CoreSpotlight
import Foundation

/// iPhone の検索（Spotlight）にお店を載せる。端末の中の索引だけで、外へは送らない。
enum SpotlightIndexer {
    static let domain = "cafe"

    /// 載せる店: 閉店・犬不可・未確認を除く
    static func items(for cafes: [Cafe]) -> [CSSearchableItem] {
        cafes.filter { !$0.isClosed && ($0.dogPolicyStatus == .allowed || $0.dogPolicyStatus == .conditional) }.map { cafe in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = cafe.name
            attributes.contentDescription = [cafe.subArea, CafePresentation.answerLine(for: cafe).main]
                .compactMap { $0 }.joined(separator: " · ")
            attributes.keywords = [cafe.subArea, cafe.nameReading, String(localized: "犬"), String(localized: "ドッグカフェ")].compactMap { $0 }
            return CSSearchableItem(uniqueIdentifier: cafe.id.uuidString, domainIdentifier: domain, attributeSet: attributes)
        }
    }

    static func reindex(_ cafes: [Cafe]) async {
        guard !cafes.isEmpty, CSSearchableIndex.isIndexingAvailable(),
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let items = items(for: cafes)
        let index = CSSearchableIndex.default()
        try? await index.deleteSearchableItems(withDomainIdentifiers: [domain])
        try? await index.indexSearchableItems(items)
    }
}
