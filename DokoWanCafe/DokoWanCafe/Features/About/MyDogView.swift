import PhotosUI
import SwiftUI

/// SafariView(sheet) 提示用の識別可能なURLラッパー
private struct AboutSafariItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// 「うちの子」タブ（再設計 段階3）。一番上にうちの子の設定（大きさ・過ごし方。変更できる）、
/// 続けて データの更新日と再読み込み・ピンと表示の見かた・このアプリについて（旧 AboutView の中身）を置く。
/// リンクは既存の `SafariView`（アプリ内ブラウザ）で開く。
struct MyDogView: View {
    /// うちの子の設定（未設定は nil）
    let dog: DogProfile?
    @ObservedObject var photoStore: DogPhotoStore
    /// 設定シートを開く（未設定なら設定、設定済みなら変更）
    let onEditDog: () -> Void
    /// データ（cafes.json）の生成日時（FR-032: 鮮度の提示）。分からなければ nil。
    let dataGeneratedAt: Date?
    let isSampleMode: Bool
    let isReloading: Bool
    let onReload: () -> Void

    @State private var safariItem: AboutSafariItem?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var showPhotoError = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            dogSection
            dataSection
            legendSection
            appSection
        }
        .navigationTitle(String(localized: "うちの子"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $safariItem) { item in
            SafariView(url: item.url)
        }
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                if data.map({ photoStore.save($0) }) != true { showPhotoError = true }
            }
        }
        .alert(String(localized: "この写真は読み込めませんでした"), isPresented: $showPhotoError) {
            Button("OK", role: .cancel) {}
        }
    }

    /// 写真と名前。写真は端末の中だけに小さくして保存する
    private func avatarRow(_ dog: DogProfile) -> some View {
        let hasPhoto = photoStore.image != nil
        return HStack(spacing: 16) {
            DogAvatarView(image: photoStore.image, size: 72)
            VStack(alignment: .leading, spacing: 0) {
                Text(dog.callName)
                    .font(.title3.bold())
                    .fixedSize(horizontal: false, vertical: true)
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    Text(hasPhoto ? "写真を変える" : "写真を選ぶ")
                        .font(.subheadline)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
                if hasPhoto {
                    Button(String(localized: "写真を消す"), role: .destructive) { photoStore.remove() }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: - うちの子

    private var dogSection: some View {
        Section {
            if let dog {
                avatarRow(dog)
                // 大きな文字では「項目名」と「値」を縦に積み、値が細い列で1文字ずつ折れないようにする
                let rowLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                rowLayout {
                    Text("大きさ")
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Text(dog.size.displayName)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                rowLayout {
                    Text("お店での過ごし方")
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    Text(dog.stylesSummary ?? String(localized: "未選択"))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                }
                .accessibilityElement(children: .combine)
                Button(action: onEditDog) {
                    Label(String(localized: "変更する"), systemImage: "pencil")
                        .frame(minHeight: 44)
                }
                .accessibilityHint(Text("大きさ・過ごし方・名前を変えます"))
            } else {
                Text("うちの子を設定すると、入れるお店がひと目で分かります")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onEditDog) {
                    Label(String(localized: "うちの子を設定する"), systemImage: "dog.fill")
                        .frame(minHeight: 44)
                }
            }
        } header: {
            Text("うちの子")
        } footer: {
            Text("設定・名前・写真はこの端末の中だけに保存され、外へは送られません。「入れる」と表示するのは、お店の情報に明記があるときだけです。")
        }
    }

    // MARK: - データ

    private var dataSection: some View {
        Section {
            HStack {
                Text("データの更新日")
                Spacer()
                Text(dataGeneratedAt.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? String(localized: "不明"))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            if isSampleMode {
                Text("サンプルデータ表示中（架空の店舗情報です）")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            Button(action: onReload) {
                HStack {
                    Label(String(localized: "再読み込み"), systemImage: "arrow.clockwise")
                    Spacer()
                    if isReloading {
                        ProgressView()
                    }
                }
                .frame(minHeight: 44)
            }
            .disabled(isReloading)
            .accessibilityHint(Text("お店のデータを最新に更新します"))
        } header: {
            Text("データ")
        } footer: {
            Text("犬同伴に関する情報は、出典URLと確認日をつけて運営が整備しています。条件や営業状況は変わることがあるため、ご来店前に必ず店舗へご確認ください。")
        }
    }

    // MARK: - ピンと表示の見かた

    private var legendSection: some View {
        Section {
            legendRow(category: .indoorOK, title: MapPinCategory.indoorOK.legendTitle, detail: String(localized: "愛犬と店内に入れます（ピンクの丸に「店内OK」）"))
            legendRow(category: .terraceOnly, title: MapPinCategory.terraceOnly.legendTitle, detail: String(localized: "テラス席は可。店内は不可または不明です（青い角丸四角に「テラスOK」）"))
            legendRow(category: .checkDetail, title: MapPinCategory.checkDetail.legendTitle, detail: String(localized: "席の種類や条件を詳細で確認（橙のしずく形・？の絵柄）"))
            legendRow(category: .unverified, title: MapPinCategory.unverified.legendTitle, detail: String(localized: "犬同伴の可否を確認できていません（グレーの菱形・肉球の絵柄）"))
            legendRow(
                category: .indoorOK,
                title: String(localized: "薄いピン"),
                detail: String(localized: "営業時間が分かっていて、今は営業時間外です"),
                isDimmed: true
            )
            legendRow(
                category: .indoorOK,
                title: String(localized: "数字つきのピン"),
                detail: String(localized: "同じ建物など、同じ場所に複数のお店があります。タップしてカードで切り替えます。ピンの色と形は代表の1店のものです。各店の可否はカードで確かめてください"),
                count: 3
            )
        } header: {
            Text("ピンと表示の見かた")
        } footer: {
            Text("「テラスのみ」と表示するのは、店内が不可と確認できているお店だけです。")
        }
    }

    private func legendRow(category: MapPinCategory, title: String, detail: String, isDimmed: Bool = false, count: Int = 1) -> some View {
        let style = MapPinStyle(category: category, isFavorite: false, isDimmed: isDimmed)
        return HStack(spacing: 12) {
            Image(uiImage: MapPinRenderer.image(for: style, count: count))
                .opacity(style.alpha)
                .frame(width: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - このアプリについて

    private var appSection: some View {
        Group {
            Section {
                HStack {
                    Text("アプリ名")
                    Spacer()
                    Text(AppEnvironment.displayName)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                HStack {
                    Text("バージョン")
                    Spacer()
                    Text(AppEnvironment.appVersion())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                linkRow(String(localized: "プライバシーポリシー"), systemImage: "hand.raised", url: AppEnvironment.privacyPolicyURL)
                linkRow(String(localized: "サポート"), systemImage: "questionmark.circle", url: AppEnvironment.supportURL)
            } header: {
                Text("このアプリについて")
            }

            Section {
                Text("位置情報の一部は、デジタル庁「アドレス・ベース・レジストリ」（公共データ利用規約（第1.0版））を Puppy With Cafe 運営が加工して作成しています。")
                    .font(.footnote)
                linkRow(String(localized: "公共データ利用規約（第1.0版）"), systemImage: "link", url: AppEnvironment.addressBaseRegistryTermsURL)
            } header: {
                Text("出典")
            }

            Section {
                Text("© 2026 Puppy With Cafe")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func linkRow(_ title: String, systemImage: String, url: URL) -> some View {
        Button {
            safariItem = AboutSafariItem(url: url)
        } label: {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
        }
        .foregroundStyle(.primary)
    }
}
