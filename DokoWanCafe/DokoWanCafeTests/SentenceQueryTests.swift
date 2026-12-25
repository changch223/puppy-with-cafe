import XCTest
@testable import DokoWanCafe

/// 「ひとことで探す」の読み取り（2.0）
final class SentenceQueryTests: XCTestCase {
    /// 2026-12-25（金）10:00 東京
    private let now = date(2026, 12, 25, 10, 0)

    private static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { Self.date(2026, 12, day, hour, minute) }

    private func area(_ name: String, _ count: Int = 10) -> SearchArea {
        SearchArea(name: name, latitude: 35.6, longitude: 139.7, count: count)
    }

    private var areas: [SearchArea] {
        ["渋谷", "新宿", "中目黒", "目黒", "浅草", "表参道・青山", "天王洲アイル", "二子玉川", "東京駅周辺", "高尾（八王子）"].map { area($0) }
    }

    private func parse(_ text: String, dog: DogProfile? = nil, now: Date? = nil) -> SentenceQuery {
        SentenceQuery.parse(text, areas: areas, dog: dog, now: now ?? self.now)
    }

    func test_場所と日時と席をまとめて読む() {
        let query = parse("土曜の14時、中目黒でテラス")
        XCTAssertEqual(query.area?.name, "中目黒")
        XCTAssertEqual(query.targetTime, date(26, 14))
        XCTAssertEqual(query.conditions, [.terrace])
        XCTAssertTrue(query.isUseful)
        XCTAssertEqual(query.labels, ["中目黒の周り", "土 14:00", "テラス席OK"])
    }

    func test_長い地名と部分の地名() {
        XCTAssertEqual(parse("青山でランチ").area?.name, "表参道・青山")
        XCTAssertEqual(parse("東京駅の近くで店内").area?.name, "東京駅周辺")
        XCTAssertEqual(parse("高尾で明日").area?.name, "高尾（八王子）")
        XCTAssertEqual(parse("目黒で明日").area?.name, "目黒")
        XCTAssertEqual(parse("明日渋谷テラス").area?.name, "渋谷")
        XCTAssertEqual(parse("渋谷駅で土曜").area?.name, "渋谷")
    }

    func test_別の地名の一部は当てない() {
        XCTAssertNil(parse("浅草橋で土曜14時").area, "浅草橋は浅草ではない")
        XCTAssertNil(parse("西新宿で土曜14時").area)
        XCTAssertNil(parse("新宿御苑で土曜14時").area)
        XCTAssertEqual(parse("浅草で土曜14時").area?.name, "浅草")
        XCTAssertEqual(parse("浅草橋より浅草で土曜").area?.name, "浅草")
    }

    func test_時刻の書き方() {
        XCTAssertEqual(parse("土曜19時30分 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜19時半 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜１９：３０ 渋谷").targetTime, date(26, 19, 30))
        XCTAssertEqual(parse("土曜の夜8時 渋谷").targetTime, date(26, 20))
        XCTAssertEqual(parse("土曜の午後1時 渋谷").targetTime, date(26, 13))
        XCTAssertEqual(parse("土曜3時 渋谷").targetTime, date(26, 15))
        XCTAssertEqual(parse("土曜の朝8時 渋谷").targetTime, date(26, 8))
        XCTAssertEqual(parse("土曜の夜12時 渋谷").targetTime, date(27, 0), "夜12時は翌日の0時")
        XCTAssertEqual(parse("土曜の深夜1時 渋谷").targetTime, date(27, 1))
        XCTAssertEqual(parse("土曜の夜 渋谷").targetTime, date(26, 18))
        XCTAssertNil(parse("渋谷で2時間").targetTime, "時間の長さは時刻ではない")
        XCTAssertNil(parse("渋谷で99時").targetTime)
    }

    func test_日の書き方() {
        XCTAssertEqual(parse("今日の15時 渋谷").targetTime, date(25, 15))
        XCTAssertEqual(parse("明日 渋谷").targetTime, date(26, 12))
        XCTAssertEqual(parse("明後日 渋谷").targetTime, date(27, 12))
        XCTAssertEqual(parse("週末 渋谷").targetTime, date(26, 12))
        XCTAssertEqual(parse("週末 渋谷", now: Self.date(2026, 12, 27, 9, 0)).targetTime, date(27, 12), "日曜なら今日")
        XCTAssertEqual(parse("金曜 渋谷").targetTime, date(25, 12))
        XCTAssertEqual(parse("15時 渋谷").targetTime, date(25, 15))
        XCTAssertEqual(parse("9時 渋谷").targetTime, date(26, 9), "今日の9時は過ぎているので明日")
    }

    func test_打ち消された条件は入れない() {
        XCTAssertEqual(parse("渋谷でテラス以外、明日").conditions, [])
        XCTAssertEqual(parse("渋谷 テラスじゃなくて店内").conditions, [.indoor])
        XCTAssertEqual(parse("雨でも渋谷で").conditions, [.indoor])
    }

    func test_犬の大きさ() {
        XCTAssertEqual(parse("渋谷で大型犬").conditions, [.largeDog])
        let small = parse("渋谷で小型犬")
        XCTAssertEqual(small.conditions, [])
        XCTAssertEqual(small.unusedDogSize, .small, "絞り込みに使えないことを画面で伝える")
        let mine = parse("渋谷で小型犬", dog: DogProfile(size: .small))
        XCTAssertEqual(mine.conditions, [.myDog])
        XCTAssertNil(mine.unusedDogSize)
        XCTAssertEqual(parse("渋谷でうちの子").conditions, [], "未設定なら絞れない")
    }

    func test_都外の地名は伝える() {
        XCTAssertEqual(parse("横浜で土曜14時").outsideTokyoName, "横浜")
        XCTAssertFalse(parse("横浜で土曜14時").isUseful)
        XCTAssertNil(parse("東京都内で土曜").outsideTokyoName, "東京都の「京都」に当てない")
    }

    func test_手がかりが少ない入力では提案しない() {
        XCTAssertFalse(parse("渋谷").isUseful)
        XCTAssertFalse(parse("テラス").isUseful)
        XCTAssertFalse(parse("").isUseful)
        XCTAssertFalse(parse("おいしいコーヒー").isUseful)
    }

    func test_AIの答えは決めた言葉だけに直す() {
        let names = ["渋谷"]
        XCTAssertEqual(
            SentenceInterpreter.canonicalText(place: "渋谷", day: "土曜", hour: 14, seat: "テラス", dogSize: "なし", wantsDogMenu: false, areaNames: names),
            "渋谷 土曜 14時 テラス"
        )
        XCTAssertNil(SentenceInterpreter.canonicalText(
            place: "架空の町", day: "いつか", hour: -1, seat: "屋根裏", dogSize: "超大型", wantsDogMenu: false, areaNames: names
        ))
        XCTAssertEqual(parse("午前6時 渋谷").targetTime, date(26, 6), "AIの朝の時刻を午後に読み替えない")
    }
}
