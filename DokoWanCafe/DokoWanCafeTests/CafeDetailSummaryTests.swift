import XCTest
@testable import DokoWanCafe

/// 店詳細の 3つの要点・曜日別表・わんちゃん向け情報・共有文・写真の帯のユニットテスト（再設計 段階1b）
final class CafeDetailSummaryTests: XCTestCase {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    /// 2026-07-06 は月曜日。東京時間で日時を作る
    private func tokyoDate(day: Int = 6, hour: Int, minute: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 7
        components.day = day
        components.hour = hour
        components.minute = minute
        components.timeZone = tokyo
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tokyo
        return calendar.date(from: components)!
    }

    private var hours: OpeningHours {
        OpeningHours(
            mon: [TimeRange(open: "09:00", close: "19:00")],
            tue: [],  // 定休
            wed: nil, // 不明
            thu: [TimeRange(open: "09:00", close: "12:00"), TimeRange(open: "13:00", close: "18:00")],
            fri: nil, sat: nil, sun: nil
        )
    }

    // MARK: - 今日

    func test_今日_営業中は閉店時刻つき() {
        let tile = CafeDetailHighlights.today(hours: hours, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(tile.title, "今日")
        XCTAssertEqual(tile.value, "営業中・19:00まで")
        XCTAssertEqual(tile.tone, .good)
    }

    func test_今日_複数時間帯では該当枠の閉店時刻() {
        let tile = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 9, hour: 10, minute: 30), timeZone: tokyo)
        XCTAssertEqual(tile.value, "営業中・12:00まで")
    }

    func test_今日_閉店まで60分以内はあと何分で閉店() {
        // 一覧の行（OpenLine）と同じ言い方にそろえる。該当枠（〜12:00）の閉店まで
        let soon = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 9, hour: 11, minute: 0), timeZone: tokyo)
        XCTAssertEqual(soon.value, "あと60分で閉店")
        XCTAssertEqual(soon.tone, .caution)
        let last = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 9, hour: 11, minute: 59), timeZone: tokyo)
        XCTAssertEqual(last.value, "あと1分で閉店")
        // 61分前はまだ閉店時刻の表示
        let before = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 9, hour: 10, minute: 59), timeZone: tokyo)
        XCTAssertEqual(before.value, "営業中・12:00まで")
        // 「いつ行く？」の時刻には出さない
        let target = CafeDetailHighlights.today(
            hours: hours, at: tokyoDate(day: 9, hour: 11, minute: 30), isTargetTime: true, timeZone: tokyo
        )
        XCTAssertEqual(target.value, "営業中・12:00まで")
    }

    func test_今日_時間外() {
        let tile = CafeDetailHighlights.today(hours: hours, at: tokyoDate(hour: 19, minute: 0), timeZone: tokyo)
        XCTAssertEqual(tile.value, "営業時間外")
        XCTAssertEqual(tile.tone, .neutral)
    }

    func test_今日_定休() {
        let tile = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 7, hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(tile.value, "本日定休")
        XCTAssertEqual(tile.tone, .caution)
    }

    func test_今日_対象時刻があればその時刻のタイルにする() {
        // 行で「月 10:00 は営業中」と出る店は、詳細でも同じ時刻の営業を示す（「今日 営業時間外」と食い違わない）
        let open = CafeDetailHighlights.today(
            hours: hours, at: tokyoDate(hour: 10, minute: 0), isTargetTime: true, timeZone: tokyo
        )
        XCTAssertEqual(open.title, "月 10:00")
        XCTAssertEqual(open.value, "営業中・19:00まで")
        XCTAssertEqual(open.tone, .good)

        let outside = CafeDetailHighlights.today(
            hours: hours, at: tokyoDate(hour: 20, minute: 0), isTargetTime: true, timeZone: tokyo
        )
        XCTAssertEqual(outside.title, "月 20:00")
        XCTAssertEqual(outside.value, "営業時間外")

        // 対象日が定休なら「本日」とは言わない
        let closed = CafeDetailHighlights.today(
            hours: hours, at: tokyoDate(day: 7, hour: 10, minute: 0), isTargetTime: true, timeZone: tokyo
        )
        XCTAssertEqual(closed.title, "火 10:00")
        XCTAssertEqual(closed.value, "定休")
        XCTAssertEqual(closed.tone, .caution)
    }

    func test_今日_対象時刻なしは今日のまま() {
        let tile = CafeDetailHighlights.today(
            hours: hours, at: tokyoDate(hour: 10, minute: 0), isTargetTime: false, timeZone: tokyo
        )
        XCTAssertEqual(tile.title, "今日")
        var cafe = makeCafe()
        cafe.hours = hours
        let all = CafeDetailHighlights.all(
            cafe: cafe, at: tokyoDate(hour: 10, minute: 0), isTargetTime: true, timeZone: tokyo
        )
        XCTAssertEqual(all[0].title, "月 10:00")
    }

    // MARK: - 要点タイルは分かっていることだけ

    func test_all_何も分からない店はタイルが1つも出ない() {
        let cafe = makeCafe()  // 営業時間・予約・大型犬いずれも未記載
        XCTAssertTrue(CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo).isEmpty)
    }

    func test_all_分かっているタイルだけ残る() {
        var cafe = makeCafe()
        cafe.lastVerified = Date()
        cafe.reservation = "予約可（電話）"
        // 営業時間なし・大型犬なし → 予約だけ
        let onlyReservation = CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(onlyReservation.map(\.title), ["予約"])
        // 営業時間と大型犬が分かれば3枚（今日・予約・大型犬の順）
        cafe.hours = hours
        cafe.dogAmenities = DogAmenities(indoor: true, terrace: nil, largeDogs: true, dogMenu: nil)
        let all = CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(all.map(\.title), ["今日", "予約", "大型犬"])
        XCTAssertFalse(all.contains { $0.tone == .unknown })
    }

    func test_all_今日は営業時間が文だけの店では営業時間は下記を残す() {
        var cafe = makeCafe()
        cafe.hoursText = "11:00〜20:00"
        let all = CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(all.map(\.value), ["営業時間は下記"])
    }

    func test_今日_不明は営業時間は分かりません() {
        // 未登録の曜日・構造化データなしのどちらでも「営業中」と推測しない
        let unknownDay = CafeDetailHighlights.today(hours: hours, at: tokyoDate(day: 8, hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(unknownDay.value, "営業時間は分かりません")
        XCTAssertEqual(unknownDay.tone, .unknown)
        XCTAssertEqual(CafeDetailHighlights.today(hours: nil, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo).value, "営業時間は分かりません")
    }

    func test_今日_曜日別がなくhours_textだけの店は営業時間は下記() {
        let tile = CafeDetailHighlights.today(
            hours: nil, hoursText: "11:00〜22:00(L.O.21:00)", at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo
        )
        XCTAssertEqual(tile.value, "営業時間は下記")
        XCTAssertEqual(tile.tone, .neutral)
        // hours_text も空白だけなら営業時間は分かりません
        let blank = CafeDetailHighlights.today(
            hours: OpeningHours(), hoursText: "  ", at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo
        )
        XCTAssertEqual(blank.value, "営業時間は分かりません")
        XCTAssertEqual(
            CafeDetailHighlights.today(hours: nil, hoursText: nil, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo).value,
            "営業時間は分かりません"
        )
    }

    func test_今日_曜日別があれば営業中の判定を優先する() {
        let tile = CafeDetailHighlights.today(
            hours: hours, hoursText: "原文", at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo
        )
        XCTAssertEqual(tile.value, "営業中・19:00まで")
    }

    // MARK: - 予約・大型犬

    func test_予約_なければ情報なし() {
        XCTAssertEqual(CafeDetailHighlights.reservation(nil).value, "情報なし")
        XCTAssertEqual(CafeDetailHighlights.reservation("  ").value, "情報なし")
        XCTAssertEqual(CafeDetailHighlights.reservation(nil).tone, .unknown)
    }

    func test_予約_短い文はそのまま長い文は省略() {
        XCTAssertEqual(CafeDetailHighlights.reservation("予約可（電話）").value, "予約可（電話）")
        let long = String(repeating: "あ", count: 40)
        let tile = CafeDetailHighlights.reservation(long)
        XCTAssertEqual(tile.value.count, CafeDetailHighlights.reservationMaxLength)
        XCTAssertTrue(tile.value.hasSuffix("…"))
    }

    func test_予約_複数行なら最初の行() {
        XCTAssertEqual(CafeDetailHighlights.reservation("予約不可\n当日のみ受付").value, "予約不可")
    }

    func test_大型犬_可_不可_情報なし() {
        XCTAssertEqual(CafeDetailHighlights.largeDogs(true).value, "可")
        XCTAssertEqual(CafeDetailHighlights.largeDogs(false).value, "不可")
        XCTAssertEqual(CafeDetailHighlights.largeDogs(nil).value, "情報なし")
        XCTAssertEqual(CafeDetailHighlights.largeDogs(true).title, "大型犬")
    }

    func test_大型犬_未確認の店は可と言い切らず中立の記載あり() {
        let yes = CafeDetailHighlights.largeDogs(true, confirmed: false)
        XCTAssertEqual(yes.value, "記載あり（未確認）")
        XCTAssertEqual(yes.tone, .neutral)
        let no = CafeDetailHighlights.largeDogs(false, confirmed: false)
        XCTAssertEqual(no.value, "記載あり（未確認）")
        XCTAssertEqual(no.tone, .neutral)
        // 記載がなければ未確認でも情報なし
        XCTAssertEqual(CafeDetailHighlights.largeDogs(nil, confirmed: false).value, "情報なし")
    }

    func test_大型犬_サイズ制限の記載がある店は条件つきで可() {
        let tile = CafeDetailHighlights.largeDogs(true, confirmed: true, hasSizeLimit: true)
        XCTAssertEqual(tile.value, "条件つきで可")
        XCTAssertNotEqual(tile.tone, .good)
    }

    func test_要点タイル_確認日なしの店の大型犬は緑にならない() {
        var cafe = makeCafe()
        cafe.dogAmenities = DogAmenities(indoor: true, terrace: nil, largeDogs: true, dogMenu: nil)
        cafe.lastVerified = nil
        let tile = CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo).first { $0.title == "大型犬" }!
        XCTAssertEqual(tile.value, "記載あり（未確認）")
        XCTAssertNotEqual(tile.tone, .good)

        cafe.lastVerified = Date(timeIntervalSince1970: 1_780_000_000)
        let confirmed = CafeDetailHighlights.all(cafe: cafe, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo).first { $0.title == "大型犬" }!
        XCTAssertEqual(confirmed.value, "可")
        XCTAssertEqual(confirmed.tone, .good)
    }

    func test_わんちゃん向け情報_未確認の店は可を緑の可にしない() {
        let rows = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: false, largeDogs: nil, dogMenu: true), confirmed: false
        )
        XCTAssertEqual(rows.map(\.state), [.unconfirmed, .unconfirmed, .unknown, .unconfirmed])
        XCTAssertEqual(rows.map(\.valueText), ["記載あり（未確認）", "記載あり（未確認）", "分かりません", "記載あり（未確認）"])
    }

    // MARK: - 曜日別の表

    func test_曜日表_7行で今日だけ強調され不明は横線() {
        let rows = CafeDetailHoursTable.rows(hours: hours, at: tokyoDate(hour: 10, minute: 0), timeZone: tokyo)
        XCTAssertEqual(rows.map(\.weekday), Weekday.allCases)
        XCTAssertEqual(rows.filter(\.isToday).map(\.weekday), [.mon])
        XCTAssertEqual(rows[0].text, "09:00〜19:00")
        XCTAssertEqual(rows[1].text, "定休")
        XCTAssertEqual(rows[2].text, "—")
        XCTAssertEqual(rows[3].text, "09:00〜12:00, 13:00〜18:00")
    }

    // MARK: - わんちゃん向け情報

    func test_わんちゃん向け情報_状態を言葉で出す() {
        let rows = CafeDetailAmenities.rows(
            DogAmenities(indoor: false, terrace: true, largeDogs: nil, dogMenu: nil)
        )
        XCTAssertEqual(rows.map(\.label), ["店内", "テラス", "大型犬", "犬メニュー"])
        XCTAssertEqual(rows.map(\.valueText), ["不可", "可", "分かりません", "分かりません"])
        XCTAssertEqual(rows.map(\.state), [.no, .yes, .unknown, .unknown])
    }

    func test_わんちゃん向け情報_サイズの条件がある店の大型犬はタイルと同じ条件つきで可() {
        let amenities = DogAmenities(indoor: true, terrace: true, largeDogs: true, dogMenu: nil)
        let limited = CafeDetailAmenities.rows(amenities, confirmed: true, hasSizeLimit: true)
        XCTAssertEqual(limited[2].valueText, "条件つきで可")
        XCTAssertEqual(limited[2].state, .conditional)
        // タイルと同じ言葉・中立
        XCTAssertEqual(CafeDetailHighlights.largeDogs(true, confirmed: true, hasSizeLimit: true).value, limited[2].valueText)
        // 条件がなければ従来どおり「可」
        XCTAssertEqual(CafeDetailAmenities.rows(amenities, confirmed: true, hasSizeLimit: false)[2].valueText, "可")
        // 不可・情報なし・未確認は条件の有無で変えない
        let no = DogAmenities(indoor: true, terrace: nil, largeDogs: false, dogMenu: nil)
        XCTAssertEqual(CafeDetailAmenities.rows(no, confirmed: true, hasSizeLimit: true)[2].valueText, "不可")
        XCTAssertEqual(CafeDetailAmenities.rows(amenities, confirmed: false, hasSizeLimit: true)[2].valueText, "記載あり（未確認）")
        // 他の行（店内・テラス）は条件があっても「可」のまま
        XCTAssertEqual(limited.map(\.valueText).prefix(2), ["可", "可"])
    }

    func test_わんちゃん向け情報_大型犬は席ごとの上限が大型犬の席だけを言う() {
        // PERFECT BEER KITCHEN 四ツ谷: size_max_indoor=large, large_dogs=nil
        let indoor = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: nil, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .large, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(indoor[2].valueText, "店内は可")
        XCTAssertEqual(indoor[2].state, .conditional)
        // AKIGAWA BASE: size_max_terrace=large
        let terrace = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .small, sizeMaxTerrace: .large, indoorStyle: nil)
        )
        XCTAssertEqual(terrace[2].valueText, "テラスは可")
        // 両方が大型犬
        let both = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .large, sizeMaxTerrace: .large, indoorStyle: nil)
        )
        XCTAssertEqual(both[2].valueText, "店内・テラスは可")
        // 上限が小型犬・中型犬の席しかなく、もう片方の席が分からない（nil）ときは文だけ言い、可に見せない
        let limited = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: nil, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .small, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(limited[2].valueText, "店内は小型犬まで")
        XCTAssertEqual(limited[2].state, .limited)
        // 可と明記された席がすべて大型犬未満、もう片方は不可（Italian Kitchen VANSAN 大泉学園店の形）→ 不可
        let blocked = CafeDetailAmenities.rows(
            DogAmenities(indoor: false, terrace: true, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: .medium, indoorStyle: nil)
        )
        XCTAssertEqual(blocked[2].valueText, "不可")
        XCTAssertEqual(blocked[2].state, .no)
        // 両方の席が大型犬未満の上限でも、大型犬の入れる席は残っていない → 不可
        let bothSmall = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .small, sizeMaxTerrace: .medium, indoorStyle: nil)
        )
        XCTAssertEqual(bothSmall[2].state, .no)
        // 上限のない席が可なら、大型犬の入れる席が残る可能性があるので不可とは言わない
        let open = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .small, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(open[2].state, .limited)
        // 席が可と明記されていない上限は言わない（推測しない）
        let notStated = CafeDetailAmenities.rows(
            DogAmenities(indoor: nil, terrace: nil, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .large, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(notStated[2].valueText, "分かりません")
        // 未確認は記載ありの中立表示
        let unconfirmed = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: nil, largeDogs: nil, dogMenu: nil, sizeMaxIndoor: .large, sizeMaxTerrace: nil, indoorStyle: nil),
            confirmed: false
        )
        XCTAssertEqual(unconfirmed[2].state, .unconfirmed)
        // large_dogs == true でも席ごとの上限があれば席ごとの文（タイルの「条件つきで可」と食い違わない。
        // Le Maghreb・a-bridge 三軒茶屋店の形: 店内は上限なし・テラスは大型犬まで）
        let leMaghreb = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: .large, indoorStyle: nil)
        )
        XCTAssertEqual(leMaghreb[2].valueText, "テラスは可")
        XCTAssertEqual(leMaghreb[2].state, .conditional)
        let yes = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: true, dogMenu: nil, sizeMaxIndoor: .small, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(yes[2].valueText, "店内は小型犬まで")
        XCTAssertEqual(yes[2].state, .limited)
        // 席ごとの上限がなければ large_dogs のとおり（true は「可」）
        let noLimit = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(noLimit[2].valueText, "可")
        // large_dogs == false は席ごとの上限があっても「不可」
        let no = CafeDetailAmenities.rows(
            DogAmenities(indoor: true, terrace: true, largeDogs: false, dogMenu: nil, sizeMaxIndoor: .large, sizeMaxTerrace: nil, indoorStyle: nil)
        )
        XCTAssertEqual(no[2].valueText, "不可")
    }

    func test_大型犬タイル_見出しの席が大型犬で入れると言えないときは条件つきで可() {
        let tokyoNoon = tokyoDate(hour: 12, minute: 0)
        func tile(_ amenities: DogAmenities, status: DogPolicyStatus = .allowed) -> CafeDetailHighlight? {
            var cafe = makeCafe()
            cafe.dogPolicyStatus = status
            cafe.lastVerified = Date(timeIntervalSince1970: 1_780_000_000)
            cafe.dogAmenities = amenities
            return CafeDetailHighlights.all(cafe: cafe, at: tokyoNoon, timeZone: tokyo).first { $0.title == "大型犬" }
        }
        // Le Maghreb・a-bridge 三軒茶屋店: 店内の見出しだが、大型犬の明記はテラスだけ
        let mismatch = tile(DogAmenities(indoor: true, terrace: nil, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: .large, indoorStyle: nil))
        XCTAssertEqual(mismatch?.value, "条件つきで可")
        XCTAssertEqual(mismatch?.tone, .neutral)
        // 見出しの席が大型犬で fits なら「可」
        let fits = tile(DogAmenities(indoor: true, terrace: nil, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: nil, indoorStyle: nil))
        XCTAssertEqual(fits?.value, "可")
        XCTAssertEqual(fits?.tone, .good)
        // 見出しが席を言わない店（席の記載なし）は今のまま
        let seatUnknown = tile(DogAmenities(indoor: nil, terrace: nil, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: nil, indoorStyle: nil))
        XCTAssertEqual(seatUnknown?.value, "可")
        // 答えのカードの「大型犬もOK」と食い違わない
        var cafe = makeCafe()
        cafe.dogPolicyStatus = .allowed
        cafe.lastVerified = Date(timeIntervalSince1970: 1_780_000_000)
        cafe.dogAmenities = DogAmenities(indoor: true, terrace: nil, largeDogs: true, dogMenu: nil, sizeMaxIndoor: nil, sizeMaxTerrace: .large, indoorStyle: nil)
        XCTAssertFalse(CafeDetailAnswer.make(cafe: cafe).notes.contains("大型犬もOK"))
        XCTAssertTrue(CafeDetailHighlights.headlineSeatIsNotLargeOK(cafe))
    }

    func test_わんちゃん向け情報_犬メニューはありなし() {
        let rows = CafeDetailAmenities.rows(
            DogAmenities(indoor: nil, terrace: nil, largeDogs: nil, dogMenu: true)
        )
        XCTAssertEqual(rows[3].valueText, "あり")
        let none = CafeDetailAmenities.rows(
            DogAmenities(indoor: nil, terrace: nil, largeDogs: nil, dogMenu: false)
        )
        XCTAssertEqual(none[3].valueText, "なし")
    }

    // MARK: - 共有文

    private func makeCafe(name: String = "テストカフェ", address: String? = "東京都渋谷区1-2-3") -> Cafe {
        Cafe(
            id: UUID(), placeID: nil, name: name,
            latitude: 35.6595, longitude: 139.7005,
            address: address, contact: nil,
            dogPolicyStatus: .allowed, dogPolicyCondition: nil,
            lastVerified: nil, representativeSourceID: nil,
            hasConflict: false, isClosed: false, area: "tokyo"
        )
    }

    func test_共有文は店名_住所_地図URL_アプリ名の順() {
        let message = CafeDetailShare.message(for: makeCafe())
        XCTAssertEqual(
            message,
            """
            テストカフェ
            東京都渋谷区1-2-3
            https://www.google.com/maps/search/?api=1&query=35.6595,139.7005
            Puppy With Cafe で見つけました
            https://apps.apple.com/jp/app/id6834169250
            """
        )
    }

    func test_共有文は住所がなければ省く() {
        let message = CafeDetailShare.message(for: makeCafe(address: nil))
        XCTAssertEqual(message.split(separator: "\n").count, 4)
        XCTAssertFalse(message.contains("東京都"))
        let blank = CafeDetailShare.message(for: makeCafe(address: "  "))
        XCTAssertEqual(blank.split(separator: "\n").count, 4)
    }

    func test_地図URLは座標で作る() {
        XCTAssertEqual(
            CafeDetailShare.mapsURL(for: makeCafe())?.absoluteString,
            "https://www.google.com/maps/search/?api=1&query=35.6595,139.7005"
        )
    }

    // MARK: - 写真の帯

    func test_帯の色は同じ店IDなら常に同じ() {
        let id = UUID()
        XCTAssertEqual(CafeDetailBand.hue(for: id), CafeDetailBand.hue(for: id))
        let fixed = UUID(uuidString: "C0000000-0000-4000-8000-000000000002")!
        XCTAssertEqual(CafeDetailBand.hue(for: fixed), CafeDetailBand.hue(for: fixed))
        XCTAssertTrue(CafeDetailBand.hues.contains(CafeDetailBand.hue(for: fixed)))
    }

    func test_帯の色は店IDによって変わりうる() {
        let hues = Set((0..<50).map { _ in CafeDetailBand.hue(for: UUID()) })
        XCTAssertGreaterThan(hues.count, 1)
    }

    func test_頭文字は先頭の記号と空白を飛ばす() {
        XCTAssertEqual(CafeDetailBand.initial(of: "君のハンバーグを食べたい渋谷店"), "君")
        XCTAssertEqual(CafeDetailBand.initial(of: "  「カフェ」"), "カ")
        XCTAssertEqual(CafeDetailBand.initial(of: "aina cafe"), "A")
        XCTAssertEqual(CafeDetailBand.initial(of: "★☆"), "")
        XCTAssertEqual(CafeDetailBand.initial(of: ""), "")
    }

    func test_小さい画像は写真として使わない() {
        XCTAssertFalse(CafeDetailBand.isUsablePhoto(size: CGSize(width: 64, height: 64)))
        XCTAssertFalse(CafeDetailBand.isUsablePhoto(size: CGSize(width: 800, height: 100)))
        XCTAssertTrue(CafeDetailBand.isUsablePhoto(size: CGSize(width: 800, height: 420)))
    }
}
