import SwiftUI
import WidgetKit

@main
struct DokoWanCafeWidgets: WidgetBundle {
    var body: some Widget { WantToGoWidget() }
}

/// 「行きたい」のお店を、今開いている店から並べるウィジェット
struct WantToGoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WantToGo", provider: WantToGoProvider()) { entry in
            WantToGoWidgetView(entry: entry)
                .containerBackground(Color(.systemBackground), for: .widget)
        }
        .configurationDisplayName("行きたいお店")
        .description("保存した「行きたい」のお店を、今開いている店から並べます。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct WantToGoEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct WantToGoProvider: TimelineProvider {
    func placeholder(in context: Context) -> WantToGoEntry {
        WantToGoEntry(date: .now, snapshot: WidgetSnapshot(items: []))
    }

    func getSnapshot(in context: Context, completion: @escaping (WantToGoEntry) -> Void) {
        completion(WantToGoEntry(date: .now, snapshot: .load()))
    }

    /// 営業中かどうかは時刻で変わるので、30分ごと・1日分の表示を先に作っておく
    func getTimeline(in context: Context, completion: @escaping (Timeline<WantToGoEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let now = Date()
        let step: TimeInterval = 30 * 60
        let next = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / step).rounded(.up) * step)
        let dates = [now] + (0..<48).map { next.addingTimeInterval(Double($0) * step) }
        completion(Timeline(entries: dates.map { WantToGoEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }
}

struct WantToGoWidgetView: View {
    let entry: WantToGoEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let items = entry.snapshot.ordered(at: entry.date)
        if items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Label("行きたい", systemImage: "pawprint.fill").font(.caption.bold())
                Text("お店の「行きたい」を押すと、ここに出ます").font(.caption)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(AppRoute.search("").url)
        } else {
            switch family {
            case .accessoryRectangular:
                row(items[0], nameLines: 1).widgetURL(AppRoute.cafe(items[0].id).url)
            case .systemSmall:
                VStack(alignment: .leading, spacing: 6) {
                    header(count: items.count)
                    row(items[0], nameLines: 3)
                    Spacer(minLength: 0)
                }
                .widgetURL(AppRoute.cafe(items[0].id).url)
            default:
                VStack(alignment: .leading, spacing: 6) {
                    header(count: items.count)
                    ForEach(items.prefix(3)) { item in
                        Link(destination: AppRoute.cafe(item.id).url) { row(item, nameLines: 1) }
                    }
                    Spacer(minLength: 0)
                }
                .widgetURL(AppRoute.saved.url)
            }
        }
    }

    private func header(count: Int) -> some View {
        Label("行きたい \(count)店", systemImage: "pawprint.fill")
            .font(.caption.bold())
            .foregroundStyle(.secondary)
    }

    private func row(_ item: WidgetSnapshot.Item, nameLines: Int) -> some View {
        let isOpen = OpeningHoursEvaluator.state(hours: item.hours, at: entry.date) == .open
        return VStack(alignment: .leading, spacing: 1) {
            Text(item.name).font(.subheadline.bold()).lineLimit(nameLines)
            HStack(spacing: 4) {
                Text(item.openText(at: entry.date))
                    .fontWeight(isOpen ? .bold : .regular)
                if let area = item.area { Text(area).foregroundStyle(.secondary) }
            }
            .font(.caption)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
