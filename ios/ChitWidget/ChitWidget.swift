// iOS home-screen widget. To enable it (one time, in Xcode):
// 1. File > New > Target > Widget Extension, name it "ChitWidget", uncheck "Include Configuration App Intent".
// 2. Replace the generated Swift file with this one.
// 3. Add the App Group "group.app.chit.reminder" to both the Runner and ChitWidget targets
//    (Signing & Capabilities > + Capability > App Groups).
// Flutter writes the data through home_widget (lib/services/widget_service.dart).
import SwiftUI
import WidgetKit

private let appGroup = "group.app.chit.reminder"

struct ChitEntry: TimelineEntry {
    let date: Date
    let title: String
    let summary: String
    let items: String
}

struct ChitProvider: TimelineProvider {
    func read() -> ChitEntry {
        let d = UserDefaults(suiteName: appGroup)
        return ChitEntry(
            date: Date(),
            title: d?.string(forKey: "widget_title") ?? "Today",
            summary: d?.string(forKey: "widget_summary") ?? "Open Chit to get started",
            items: d?.string(forKey: "widget_items") ?? "")
    }
    func placeholder(in context: Context) -> ChitEntry { read() }
    func getSnapshot(in context: Context, completion: @escaping (ChitEntry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ChitEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .after(Date().addingTimeInterval(1800))))
    }
}

struct ChitWidgetView: View {
    let entry: ChitEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.headline).foregroundColor(.white)
            Text(entry.summary).font(.caption).foregroundColor(.white.opacity(0.8))
            Text(entry.items).font(.footnote).foregroundColor(.white).lineLimit(5).padding(.top, 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0, green: 0.47, blue: 0.42), Color(red: 0, green: 0.3, blue: 0.25)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

@main
struct ChitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ChitWidget", provider: ChitProvider()) { entry in
            ChitWidgetView(entry: entry)
        }
        .configurationDisplayName("Chit · Today")
        .description("What is still left to do today.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
