import CoreLocation
import SwiftUI

/// 検索画面（再設計 段階1a。旧 AreaPickerView を置き換える全画面。さがす体験 第2弾で候補を4つに分けた）。
/// 入力中: 条件（テラスなど）・エリア・お店（店名の部分一致）・ほかの場所（地図で探す）。端末の中だけで計算し、打っている途中は外へ何も送らない。
/// 入力前: 現在地の周り・近くのエリア・最近（場所と見たお店）・行きたい。
struct CafeSearchView: View {
    /// 読み込み済みの全店（閉店は検索側で除く）
    let allCafes: [Cafe]
    @ObservedObject var recentSearchStore: RecentSearchStore
    /// 行きたいの店の id（打つ前の「行きたい」と、候補の並びに使う）
    let wantToGoIDs: Set<UUID>
    /// 今の起点（条件の行のサブ行に「◯◯の周り」と出す）
    let origin: SearchOrigin
    /// 今の起点の座標（距離と近い順に使う。まだ無ければ nil）
    let originCoordinate: CLLocationCoordinate2D?
    /// 営業の判定に使う時刻（今、または「いつ行く？」の対象時刻）
    let referenceTime: Date
    let isTargetTime: Bool
    let onSelectOrigin: (SearchOrigin) -> Void
    /// 条件の提案を押した（フィルタをオンにして画面を閉じる。起点は変えない）
    let onApplyConditions: ([SearchCondition]) -> Void
    /// 「場面から探す」のボタンを押した（それまでの条件を場面の条件に置き換えて画面を閉じる。起点は変えない）
    let onSelectScene: (SearchScene) -> Void
    /// 「ひとことで探す」（それまでの条件を読み取った条件に置き換えて画面を閉じる。場所が読み取れたら起点も変える）
    let onSelectSentence: (SentenceQuery) -> Void
    let onSelectCafe: (Cafe) -> Void
    /// 開いたときに入れておく言葉（ウィジェット・Siri などから）
    var initialQuery = ""
    let onCancel: () -> Void

    @State private var query = ""
    @State private var isSearching = false
    @State private var errorMessage: String?
    /// エリアの索引（`sub_area` とプリセットから。画面を開いたときに一度だけ作る）
    @State private var areaIndex: [SearchArea] = []
    /// 正規化した掲載店の名前（店名そのものを打ったときは条件を出さない）
    @State private var shopNames: Set<String> = []
    /// 実行中の場所検索。キャンセルや画面を閉じたときに取り消し、検索地点・最近の検索を変えない。
    @State private var placeSearchTask: Task<Void, Never>?
    /// 内蔵AIが読み取った結果（`query` がその文のままのときだけ使う）
    @State private var aiReading: (text: String, result: SentenceQuery?)?
    @State private var isReadingWithAI = false
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dogProfile) private var dog
    // GeocodingService はキャッシュ等の共有状態を持たないため画面ごとに生成する
    private let geocodingService = GeocodingService()

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasMyDog: Bool { dog != nil }

    private var areaMatches: [SearchArea] {
        SearchSuggestion.areas(matching: query, in: areaIndex)
    }

    private func rebuildIndex() {
        areaIndex = SearchSuggestion.buildIndex(cafes: allCafes, presets: ManualArea.tokyoPresets)
        // 読みも含める（「◯◯ テラス」のように読みを全部打ったときも、店を探しているとみなして条件を出さない）
        shopNames = Set(allCafes.filter { !$0.isClosed }.flatMap { cafe in
            [cafe.name, cafe.nameReading].compactMap { $0 }.filter { !$0.isEmpty }.map(CafeNameSearch.normalize)
        })
    }

    private var conditionMatches: [SearchCondition] {
        SearchSuggestion.conditions(for: query, hasMyDog: hasMyDog, shopNames: shopNames)
    }

    private var comboMatch: SearchCombo? {
        SearchSuggestion.combo(for: query, areas: areaIndex, hasMyDog: hasMyDog)
    }

    /// 今の入力から読み取った「ひとこと」
    private var parsedSentence: SentenceQuery {
        SentenceQuery.parse(query, areas: areaIndex, dog: dog, now: Date())
    }

    /// 「ひとことで探す」の行に出すもの。店名に当たる入力では出さない（店を探しているので）
    private func sentenceMatch(hasShops: Bool) -> SentenceQuery? {
        guard !hasShops else { return nil }
        let parsed = parsedSentence
        return parsed.isUseful ? parsed : nil
    }

    private var hasShopMatches: Bool {
        !SearchSuggestion.shops(matching: query, in: allCafes, wantToGoIDs: [], origin: nil, limit: 1).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            List {
                if trimmedQuery.isEmpty {
                    idleSections
                } else {
                    typingSections
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color(.systemBackground))
        .onAppear {
            isFocused = true
            if query.isEmpty { query = initialQuery }
            rebuildIndex()
            // 閉店・削除で見えなくなった「見たお店」は、上限の枠をふさがないよう消す。
            // データをまだ読み込めていない（空の）ときは、全部消してしまわないよう何もしない
            if !allCafes.isEmpty {
                recentSearchStore.removeCafes(notIn: Set(allCafes.filter { !$0.isClosed }.map(\.id)))
            }
        }
        // 画面を開いている間に裏でデータが更新されたら、索引も作り直す
        .onChange(of: allCafes) { _, _ in rebuildIndex() }
        .onDisappear { placeSearchTask?.cancel() }
    }

    // MARK: - 検索欄

    private var searchField: some View {
        // 大きな文字では「キャンセル」が縦に折れて読めなくなるため、入力欄の上に右寄せで出す
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if dynamicTypeSize.isAccessibilitySize { cancelButton }
            fieldBox
            if !dynamicTypeSize.isAccessibilitySize { cancelButton }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var cancelButton: some View {
        Button(String(localized: "キャンセル")) {
            placeSearchTask?.cancel()
            onCancel()
        }
        .lineLimit(1)
        .fixedSize()
        .frame(minHeight: 44)
    }

    private var fieldBox: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(String(localized: "店名・駅・ひとことで"), text: $query)
                .focused($isFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { submit() }
                .onChange(of: query) { _, _ in errorMessage = nil }
            if isSearching {
                ProgressView()
            } else if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 44)
                }
                .accessibilityLabel(Text("入力を消す"))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 入力前

    @ViewBuilder
    private var idleSections: some View {
        Section {
            Button {
                onSelectOrigin(.currentLocation)
            } label: {
                Label(String(localized: "現在地の周りで探す"), systemImage: "location.fill")
                    .foregroundStyle(Color.brand)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }

        if !sentenceExamples.isEmpty {
            Section {
                ForEach(sentenceExamples, id: \.self) { example in
                    Button {
                        query = example
                    } label: {
                        Label(example, systemImage: "text.magnifyingglass")
                            .foregroundStyle(Color.primary)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .accessibilityHint(Text("この文を検索欄に入れます"))
                }
            } header: {
                Text("ひとことで探す（例）")
            }
        }

        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(SearchScene.allCases) { scene in
                    Button {
                        onSelectScene(scene)
                    } label: {
                        Label(scene.title, systemImage: scene.systemImage)
                            .font(.subheadline.bold())
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(Capsule().fill(Color(.secondarySystemBackground)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(scene.spokenHint))
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        } header: {
            Text("場面から探す")
        }

        let nearbyAreas = SearchSuggestion.nearbyAreas(in: areaIndex, origin: originCoordinate)
        if !nearbyAreas.isEmpty {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(nearbyAreas) { area in
                            Button {
                                select(area)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(area.name)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(Color.primary)
                                    Text(verbatim: "\(area.count)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .lineLimit(1)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(Capsule().fill(Color(.secondarySystemBackground)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("\(area.name)、掲載\(area.count)店"))
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            } header: {
                Text("近くのエリア")
            }
        }

        // 見たお店は、データに残っている営業中の店だけを出す
        let recents = recentSearchStore.entries.filter { entry in
            guard let id = entry.cafeID else { return true }
            return allCafes.contains { $0.id == id && !$0.isClosed }
        }
        if !recents.isEmpty {
            Section {
                ForEach(recents) { entry in
                    recentRow(entry)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                recentSearchStore.remove(entry)
                            } label: {
                                Label(String(localized: "削除"), systemImage: "trash")
                            }
                        }
                }
            } header: {
                recentHeader
            }
        }

        let wantToGo = SearchSuggestion.wantToGoShops(in: allCafes, wantToGoIDs: wantToGoIDs, origin: originCoordinate)
        if !wantToGo.isEmpty {
            Section {
                ForEach(wantToGo) { cafe in
                    shopButton(cafe)
                }
            } header: {
                Text("行きたい")
            }
        }
    }

    /// 「最近」の見出しと、右の「すべて消す」。大きな文字では縦に積む
    private var recentHeader: some View {
        let clearAll = Button(String(localized: "すべて消す")) {
            recentSearchStore.removeAll()
        }
        .font(.subheadline)
        .textCase(nil)
        .frame(minHeight: 44)
        return ViewThatFits(in: .horizontal) {
            HStack {
                Text("最近")
                Spacer(minLength: 8)
                clearAll.lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("最近")
                clearAll
            }
        }
    }

    @ViewBuilder
    private func recentRow(_ entry: RecentSearch) -> some View {
        if let id = entry.cafeID, let cafe = allCafes.first(where: { $0.id == id }) {
            // 見たお店: 名前・「見たお店 · エリア」・タグ
            let parts = [String(localized: "見たお店")] + [areaName(of: cafe)].compactMap { $0 }
            Button {
                openCafe(cafe)
            } label: {
                CafeSearchRow(cafe: cafe, subtitle: parts.joined(separator: " · "), spokenParts: parts)
            }
            .buttonStyle(.plain)
        } else {
            Button {
                select(name: entry.name, latitude: entry.latitude, longitude: entry.longitude)
            } label: {
                Label(entry.name, systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(Color.primary)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
    }

    private func areaName(of cafe: Cafe) -> String? {
        guard let name = cafe.subArea?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    // MARK: - 入力中

    @ViewBuilder
    private var typingSections: some View {
        let matchedCombo = comboMatch
        let conditions = conditionMatches
        let areas = areaMatches
        let shops = SearchSuggestion.shops(
            matching: query, in: allCafes, wantToGoIDs: wantToGoIDs, origin: originCoordinate
        )

        let sentence = sentenceMatch(hasShops: !shops.isEmpty)
        let outsideName = shops.isEmpty && areas.isEmpty ? parsedSentence.outsideTokyoName : nil

        // ひとことで探す
        if let sentence {
            Section {
                sentenceRow(sentence, isAI: false)
            } header: {
                Text("ひとことで探す")
            }
        } else if let outsideName {
            Section {
                NoticeRow(
                    title: String(localized: "「\(outsideName)」のお店はまだ載っていません"),
                    detail: String(localized: "今は東京都内のお店だけです。都内の場所で試してください")
                )
            }
        } else {
            aiSection(hasShops: !shops.isEmpty)
        }

        // (a) 条件（ひとことの行と同じ内容になる組み合わせは重ねて出さない）
        let combo = sentence == nil ? matchedCombo : nil
        if combo != nil || !conditions.isEmpty {
            Section {
                if let combo {
                    SuggestionRow(
                        systemImage: "line.3.horizontal.decrease.circle.fill",
                        title: combo.title(isTargetTime: isTargetTime),
                        subtitle: String(localized: "起点を\(combo.area.name)に変えて、地図の条件もオンにします"),
                        spokenText: String(localized: "\(combo.title(isTargetTime: isTargetTime))。起点を変えて、地図の条件をオンにします")
                    ) {
                        selectCombo(combo)
                    }
                }
                ForEach(conditions, id: \.self) { condition in
                    SuggestionRow(
                        systemImage: "line.3.horizontal.decrease.circle",
                        title: condition.title(isTargetTime: isTargetTime),
                        subtitle: condition.subtitle(originName: origin.displayName, isTargetTime: isTargetTime),
                        spokenText: condition.spokenText(isTargetTime: isTargetTime)
                    ) {
                        onApplyConditions([condition])
                    }
                }
            } header: {
                Text("条件")
            }
        }

        // (b) エリア
        if !areas.isEmpty {
            Section {
                ForEach(areas) { area in
                    SuggestionRow(
                        systemImage: "mappin.circle",
                        title: String(localized: "\(area.name)の周り"),
                        subtitle: String(localized: "掲載 \(area.count)店"),
                        spokenText: String(localized: "\(area.name)の周り、掲載\(area.count)店")
                    ) {
                        select(area)
                    }
                }
            } header: {
                Text("エリア")
            }
        }

        // (c) お店
        if !shops.isEmpty {
            Section {
                ForEach(shops) { cafe in
                    shopButton(cafe)
                }
            } header: {
                Text("お店")
            }
        }

        // 見つからないとき: どれにも当たらなければ、先頭に案内を出す（押せない行。下の「ほかの場所」へ進める）
        if sentence == nil, outsideName == nil, SearchSuggestion.hasNoMatch(query: query, hasCombo: combo != nil, conditions: conditions, areas: areas, shops: shops) {
            Section {
                NoShopNoticeRow(query: trimmedQuery)
            }
        }

        // (d) ほかの場所
        Section {
            SuggestionRow(
                systemImage: "magnifyingglass",
                title: String(localized: "地図で「\(trimmedQuery)」を探す"),
                subtitle: String(localized: "駅名・住所を Apple のマップで探します"),
                spokenText: String(localized: "地図で「\(trimmedQuery)」を探す。駅名・住所を Apple のマップで探します")
            ) {
                startPlaceSearch()
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("ほかの場所")
        }
    }

    /// 候補・行きたいのお店の行。押すと検索画面を閉じて地図の上のカードを開く
    private func shopButton(_ cafe: Cafe) -> some View {
        let subtitle = SearchShopSubtitle.make(
            cafe: cafe, origin: originCoordinate, at: referenceTime, isTargetTime: isTargetTime
        )
        return Button {
            openCafe(cafe)
        } label: {
            CafeSearchRow(cafe: cafe, subtitle: subtitle.text, spokenParts: subtitle.spokenParts)
        }
        .buttonStyle(.plain)
    }

    // MARK: - ひとことで探す

    /// 押すと検索欄に入る例。場所は近くのエリアの名前を使う
    private var sentenceExamples: [String] {
        let names = SearchSuggestion.nearbyAreas(in: areaIndex, origin: originCoordinate, limit: 2)
            .map { SearchArea.parts(of: $0.name).first ?? $0.name.replacingOccurrences(of: "駅周辺", with: "") }
        guard let first = names.first else { return [] }
        // 土曜は「土曜の14時」がもう過ぎていることがあるので、日曜の例にする
        let isSaturday = TargetTime.weekdayName(of: Date()) == TargetTime.weekdayName(of: Date(timeIntervalSince1970: 2 * 86_400))
        return [
            isSaturday ? String(localized: "日曜の14時、\(first)でテラス") : String(localized: "土曜の14時、\(first)でテラス"),
            String(localized: "明日のお昼、\(names.last ?? first)で店内"),
        ]
    }

    private func sentenceRow(_ sentence: SentenceQuery, isAI: Bool) -> some View {
        let title = sentence.labels.joined(separator: " · ")
        var notes: [String] = []
        if isAI { notes.append(String(localized: "AIが読み取った条件です。違うときは言葉を変えてください")) }
        if sentence.area == nil {
            notes.append(String(localized: "場所は読み取れなかったので、\(origin.displayName)の周りで探します"))
        }
        if let size = sentence.unusedDogSize {
            notes.append(String(localized: "「\(size.displayName)」は、うちの子に設定すると絞り込めます"))
        }
        if sentence.needsDogProfile {
            notes.append(String(localized: "「うちの子OK」は、うちの子を設定すると絞り込めます"))
        }
        if sentence.hasUnusableTime {
            notes.append(String(localized: "日時は使えませんでした。今日から1週間の、これからの時刻を「いつ行く？」で選べます"))
        }
        let subtitle = notes.isEmpty ? String(localized: "この条件で地図に出します") : notes.joined(separator: "\n")
        return SuggestionRow(
            systemImage: isAI ? "sparkles" : "text.magnifyingglass",
            title: title, subtitle: subtitle,
            spokenText: String(localized: "\(title)で探す。\(subtitle)")
        ) {
            selectSentence(sentence)
        }
    }

    /// 辞書で読み取れなかった文だけ、対応する iPhone では内蔵AIで読み取れる（押したときだけ動く。端末の外へは送らない）
    @ViewBuilder
    private func aiSection(hasShops: Bool) -> some View {
        if !hasShops, trimmedQuery.count >= 6, areaMatches.isEmpty, conditionMatches.isEmpty, SentenceInterpreter.isAvailable {
            Section {
                if let aiReading, aiReading.text == trimmedQuery {
                    if let result = aiReading.result {
                        sentenceRow(result, isAI: true)
                    } else {
                        NoticeRow(
                            title: String(localized: "条件を読み取れませんでした"),
                            detail: String(localized: "場所・曜日・時間・席のどれかを書いてください")
                        )
                    }
                } else {
                    SuggestionRow(
                        systemImage: "sparkles",
                        title: isReadingWithAI ? String(localized: "読み取っています…") : String(localized: "この文をAIで読み取る"),
                        subtitle: String(localized: "iPhone の中のAIが条件に直します。文は外へ送られません"),
                        spokenText: String(localized: "この文をAIで読み取る。文は外へ送られません")
                    ) {
                        readWithAI()
                    }
                    .disabled(isReadingWithAI)
                }
            } header: {
                Text("ひとことで探す")
            }
        }
    }

    private func readWithAI() {
        let text = trimmedQuery
        isReadingWithAI = true
        Task {
            let rewritten = await SentenceInterpreter.rewrite(text, areaNames: areaIndex.map(\.name))
            isReadingWithAI = false
            let result = rewritten.map { SentenceQuery.parse($0, areas: areaIndex, dog: dog, now: Date()) }
            aiReading = (text, result.flatMap { $0.clueCount > 0 ? $0 : nil })
        }
    }

    private func selectSentence(_ sentence: SentenceQuery) {
        onSelectSentence(sentence)
        if let area = sentence.area { select(area) }
    }

    // MARK: - 選ぶ

    /// 検索画面からお店を開く。最近に「見たお店」として残してから、カード（または詳細）を開く
    private func openCafe(_ cafe: Cafe) {
        recentSearchStore.addViewedCafe(cafe)
        onSelectCafe(cafe)
    }

    private func select(_ area: SearchArea) {
        select(name: area.name, latitude: area.latitude, longitude: area.longitude)
    }

    /// 組み合わせ: 起点をそのエリアに変え（最近の検索に残す）、フィルタもオンにする
    private func selectCombo(_ combo: SearchCombo) {
        onApplyConditions(combo.conditions)
        select(combo.area)
    }

    /// キーボードの「検索」: 組み合わせ → エリアの候補の先頭 → 条件だけが当たるなら条件をオン → 無ければ地図で探す
    /// （「テラス」で検索を押して、どこかの「〇〇テラス」へ起点が飛ばないように）
    private func submit() {
        if let sentence = sentenceMatch(hasShops: hasShopMatches) {
            selectSentence(sentence)
        } else if let combo = comboMatch {
            selectCombo(combo)
        } else if let area = areaMatches.first {
            select(area)
        } else if !conditionMatches.isEmpty {
            onApplyConditions(conditionMatches)
        } else {
            startPlaceSearch()
        }
    }

    // MARK: - 場所の検索

    private func select(name: String, latitude: Double, longitude: Double) {
        recentSearchStore.add(name: name, latitude: latitude, longitude: longitude)
        onSelectOrigin(.searched(name: name, latitude: latitude, longitude: longitude))
    }

    private func startPlaceSearch() {
        guard !isSearching else { return }
        placeSearchTask = Task { await searchPlace() }
    }

    /// 入力語を `GeocodingService` で場所として引き、成功したら検索地点をそこへ変えて地図に戻る。
    /// Appleへ送信されるのは入力した検索クエリの文字列のみで、GPS現在地は送らない（憲章 原則III）。
    private func searchPlace() async {
        guard !isSearching, let normalized = GeocodingService.PureLogic.normalizedQuery(query) else { return }
        errorMessage = nil
        isSearching = true
        defer { isSearching = false }

        let found = await geocodingService.search(normalized)
        // 検索の途中でキャンセルされたら、検索地点も最近の検索も変えず、何も出さない
        guard !Task.isCancelled else { return }
        guard let result = found else {
            errorMessage = String(localized: "場所が見つかりませんでした。駅名や地名で試してください")
            return
        }
        select(name: result.name, latitude: result.coordinate.latitude, longitude: result.coordinate.longitude)
    }
}

/// 検索候補のお店の行: 名前・2行目（エリア · 距離 · 営業など）・答え1行・写真（キャッシュのみ）
private struct CafeSearchRow: View {
    let cafe: Cafe
    /// 2行目の文字（無ければ出さない）
    let subtitle: String?
    /// VoiceOver で店名に続けて読む部分（エリア・距離・営業など）
    let spokenParts: [String]
    @Environment(\.dogProfile) private var dog

    var body: some View {
        HStack(spacing: 12) {
            CafeThumbnailView(cafe: cafe, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(cafe.name)
                    .font(.subheadline.bold())
                    .lineLimit(2)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                AnswerLineView(cafe: cafe)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityText: String {
        var parts = [cafe.name] + spokenParts
        parts.append(CafePresentation.answerLine(for: cafe, dog: dog).spoken)
        return parts.joined(separator: "、")
    }
}

/// 押せない案内の行（2.0）
private struct NoticeRow: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 入力がお店・エリア・条件のどれにも当たらないときの案内（押せない行）。大きな文字では折り返して全文を出す。
private struct NoShopNoticeRow: View {
    let query: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text("「\(query)」という名前の掲載店はありません")
                    .font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text("駅名やエリア名でも探せます")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 条件・エリア・ほかの場所の提案の行: アイコン・タイトル・サブ行。大きな文字では折り返して全文を出す。
private struct SuggestionRow: View {
    let systemImage: String
    let title: String
    let subtitle: String
    let spokenText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(Color.brand)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenText))
        .accessibilityAddTraits(.isButton)
    }
}
