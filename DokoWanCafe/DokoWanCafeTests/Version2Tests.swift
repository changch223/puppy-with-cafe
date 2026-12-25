import XCTest
@testable import DokoWanCafe

/// 2.0 で足した純ロジックと端末ローカルの保存
@MainActor
final class Version2Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func defaults() -> UserDefaults {
        let name = "v2-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    private func cafe(_ name: String = "店", id: UUID = UUID(), closed: Bool = false, status: DogPolicyStatus = .allowed) -> Cafe {
        Cafe(id: id, placeID: nil, name: name, latitude: 35.6, longitude: 139.7, address: nil, contact: nil,
             dogPolicyStatus: status, dogPolicyCondition: nil, lastVerified: now, representativeSourceID: nil,
             hasConflict: false, isClosed: closed, area: "tokyo")
    }

    // MARK: 犬の名前

    func test_名前が無い以前の保存データも読める() throws {
        let old = Data(#"{"size":"small","styles":["hold"]}"#.utf8)
        let dog = try JSONDecoder().decode(DogProfile.self, from: old)
        XCTAssertNil(dog.name)
        XCTAssertEqual(dog.callName, "うちの子")
    }

    func test_名前の整え方と表示() {
        XCTAssertNil(DogProfile(size: .small, name: "  \n ").name)
        XCTAssertEqual(DogProfile(size: .small, name: " ハナ ").name, "ハナ")
        XCTAssertEqual(DogProfile(size: .small, name: String(repeating: "あ", count: 30)).name?.count, DogProfile.maxNameLength)
        var target = cafe()
        target.dogAmenities = DogAmenities(indoor: true, terrace: nil, largeDogs: nil, dogMenu: nil)
        let dog = DogProfile(size: .small, name: "ハナ")
        XCTAssertEqual(CafePresentation.answerLine(for: target, dog: dog).main, "ハナは店内OK")
        XCTAssertEqual(DogFit.evaluate(cafe: target, dog: dog).detailLine, "ハナ（小型犬）は：店内で過ごせます")
    }

    // MARK: 写真

    func test_写真は小さくして保存し消せる() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DogPhotoStore(directory: folder)
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 1000)).jpegData(withCompressionQuality: 0.8) {
            UIColor.brown.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 1500, height: 1000))
        }
        XCTAssertTrue(store.save(big))
        let saved = try XCTUnwrap(DogPhotoStore(directory: folder).image)
        XCTAssertLessThanOrEqual(max(saved.size.width * saved.scale, saved.size.height * saved.scale), CGFloat(DogPhotoStore.maxPixel))
        XCTAssertFalse(store.save(Data("x".utf8)), "画像でないデータは断る")
        XCTAssertNotNil(store.image, "失敗しても今の写真は残る")
        store.remove()
        XCTAssertNil(DogPhotoStore(directory: folder).image)
    }

    // MARK: 評価のお願い

    func test_評価は2軒目の行ったの直後だけ頼み間隔を空ける() {
        XCTAssertFalse(ReviewPrompt.shouldAsk(visitedBefore: 0, visitedAfter: 1, lastAsked: nil, now: now))
        XCTAssertTrue(ReviewPrompt.shouldAsk(visitedBefore: 1, visitedAfter: 2, lastAsked: nil, now: now))
        XCTAssertFalse(ReviewPrompt.shouldAsk(visitedBefore: 3, visitedAfter: 2, lastAsked: nil, now: now), "外したときは頼まない")
        XCTAssertFalse(ReviewPrompt.shouldAsk(visitedBefore: 4, visitedAfter: 5, lastAsked: now.addingTimeInterval(-86_400 * 30), now: now))
        XCTAssertTrue(ReviewPrompt.shouldAsk(visitedBefore: 4, visitedAfter: 5, lastAsked: now.addingTimeInterval(-86_400 * 121), now: now))
    }

    // MARK: 行き先

    func test_行き先のURLは往復できる() throws {
        let id = UUID()
        for route in [AppRoute.cafe(id), .saved, .search("土曜14時 渋谷&テラス")] {
            XCTAssertEqual(AppRoute(url: route.url), route)
        }
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "puppywithcafe://cafe/abc"))))
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "puppywithcafe://other"))))
        XCTAssertNil(AppRoute(url: try XCTUnwrap(URL(string: "https://example.com/cafe/\(id)"))))
    }

    // MARK: 自分の記録

    func test_記録とメモは残り空にすると消える() {
        let store = defaults(), id = UUID(), date = now
        let first = VisitRecordStore(defaults: store, now: { date })
        first.setOutcome(.refused, for: id)
        first.setMemo("入口に張り紙", for: id)
        let second = VisitRecordStore(defaults: store)
        XCTAssertEqual(second.record(for: id).outcome, .refused)
        XCTAssertEqual(second.record(for: id).memo, "入口に張り紙")
        XCTAssertEqual(second.record(for: id).outcomeDate, date)
        second.setOutcome(nil, for: id)
        second.setMemo("", for: id)
        XCTAssertTrue(VisitRecordStore(defaults: store).records.isEmpty)
    }

    func test_知らせるメールに自分用のメモを入れない() throws {
        let record = VisitRecord(outcome: .refused, outcomeDate: now, memo: "ひみつのメモ")
        let url = try XCTUnwrap(VisitReportMail.url(cafe: cafe("A&B+C"), record: record))
        XCTAssertEqual(url.scheme, "mailto")
        let text = try XCTUnwrap(url.absoluteString.removingPercentEncoding)
        XCTAssertTrue(text.contains("A&B+C") && text.contains("断られた"))
        XCTAssertFalse(text.contains("ひみつ"))
        XCTAssertFalse(url.absoluteString.contains("+"))
        XCTAssertNil(VisitReportMail.url(cafe: cafe(), record: VisitRecord(memo: "メモだけ")))
    }

    // MARK: 保存した店の変化

    func test_初めて見る店は黙って覚え変わったら知らせ確認で消える() {
        let store = SavedChangesStore(defaults: defaults())
        var shop = cafe("A")
        store.update(savedIDs: [shop.id], cafes: [shop])
        XCTAssertTrue(store.changes.isEmpty)
        shop.hoursText = "10時から"
        shop.dogPolicyStatus = .conditional
        store.update(savedIDs: [shop.id], cafes: [shop])
        XCTAssertEqual(store.changes.map(\.kinds), [[.dogPolicy, .hours]])
        store.acknowledge()
        XCTAssertTrue(store.changes.isEmpty)
        store.update(savedIDs: [shop.id], cafes: [shop])
        XCTAssertTrue(store.changes.isEmpty)
    }

    func test_閉店と掲載終了は一度だけ知らせる() {
        let store = SavedChangesStore(defaults: defaults())
        let closing = cafe("A"), leaving = cafe("B"), other = cafe("C")
        let ids: Set<UUID> = [closing.id, leaving.id]
        store.update(savedIDs: ids, cafes: [closing, leaving, other])
        var closed = closing
        closed.isClosed = true
        store.update(savedIDs: ids, cafes: [closed, other])
        XCTAssertEqual(store.changes.map(\.kinds), [[.closed], [.removed]])
        XCTAssertFalse(store.changes.contains(where: \.canOpen))
        store.acknowledge()
        store.update(savedIDs: ids, cafes: [closed, other])
        XCTAssertTrue(store.changes.isEmpty)
        // 休業から戻った店も知らせ、そのあとの変化も見る
        store.update(savedIDs: ids, cafes: [closing, other])
        XCTAssertEqual(store.changes.map(\.kinds), [[.reopened]])
        XCTAssertTrue(store.changes.allSatisfy(\.canOpen))
        store.acknowledge()
        store.update(savedIDs: ids, cafes: [closed, other])
        XCTAssertEqual(store.changes.map(\.kinds), [[.closed]])
    }

    func test_データが空のときは掲載終了と言わない() {
        let shop = cafe()
        XCTAssertTrue(SavedChanges.diff(baseline: [shop.id: SavedCafeSnapshot(cafe: shop)], savedIDs: [shop.id], cafes: []).isEmpty)
    }

    func test_保存を外した店は知らせない() {
        let shop = cafe()
        var changed = shop
        changed.hoursText = "変わった"
        XCTAssertTrue(SavedChanges.diff(baseline: [shop.id: SavedCafeSnapshot(cafe: shop)], savedIDs: [], cafes: [changed]).isEmpty)
    }

    // MARK: ウィジェット

    func test_ウィジェットは開いている店を先にし読み書きできる() {
        let open = OpeningHours(mon: [TimeRange(open: "00:00", close: "24:00")], tue: [TimeRange(open: "00:00", close: "24:00")],
                                wed: [TimeRange(open: "00:00", close: "24:00")], thu: [TimeRange(open: "00:00", close: "24:00")],
                                fri: [TimeRange(open: "00:00", close: "24:00")], sat: [TimeRange(open: "00:00", close: "24:00")],
                                sun: [TimeRange(open: "00:00", close: "24:00")])
        let unknown = WidgetSnapshot.Item(id: UUID(), name: "不明", area: nil, hours: nil)
        let always = WidgetSnapshot.Item(id: UUID(), name: "いつでも", area: "渋谷", hours: open)
        let snapshot = WidgetSnapshot(items: [unknown, always])
        XCTAssertEqual(snapshot.ordered(at: now).map(\.name), ["いつでも", "不明"])
        XCTAssertEqual(unknown.openText(at: now), "営業時間は不明")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(snapshot.save(to: url))
        XCTAssertFalse(snapshot.save(to: url), "同じ内容なら書かない")
        XCTAssertEqual(WidgetSnapshot.load(from: url), snapshot)
    }

    // MARK: 広告

    func test_広告は正しいIDで日本のときだけ() {
        let real = AdsPolicy.IDs(app: "ca-app-pub-1234567890123456~1234567890", bannerUnit: "ca-app-pub-1234567890123456/1234567890")
        let test = AdsPolicy.IDs(app: "ca-app-pub-3940256099942544~1458002511", bannerUnit: "ca-app-pub-3940256099942544/2435281174")
        XCTAssertNotNil(real)
        XCTAssertNil(AdsPolicy.IDs(app: "", bannerUnit: ""))
        XCTAssertNil(AdsPolicy.IDs(app: "ca-app-pub-1234567890123456/1234567890", bannerUnit: "ca-app-pub-1234567890123456~1234567890"), "取り違え")
        func allowed(_ ids: AdsPolicy.IDs?, debug: Bool = false, store: String? = "JPN", zone: String = "Asia/Tokyo") -> Bool {
            AdsPolicy.isAllowed(ids: ids, isDebugBuild: debug, storefront: store, timeZoneID: zone)
        }
        XCTAssertTrue(allowed(real))
        XCTAssertFalse(allowed(test), "本番の版ではテスト用IDを使わない")
        XCTAssertTrue(allowed(test, debug: true))
        XCTAssertFalse(allowed(real, store: "FRA"))
        XCTAssertFalse(allowed(real, store: nil))
        XCTAssertFalse(allowed(real, zone: "Europe/Paris"))
        XCTAssertFalse(allowed(nil, debug: true))
    }

    // MARK: Spotlight

    func test_検索に載せるのは犬OKの店だけ() {
        let items = SpotlightIndexer.items(for: [
            cafe("可"), cafe("条件", status: .conditional), cafe("不可", status: .notAllowed),
            cafe("未確認", status: .unverified), cafe("閉店", closed: true),
        ])
        XCTAssertEqual(items.compactMap(\.attributeSet.title), ["可", "条件"])
    }
}
