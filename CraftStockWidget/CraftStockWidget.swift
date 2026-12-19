import WidgetKit
import SwiftUI

struct CraftStockTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CraftStockWidgetEntry {
        CraftStockWidgetEntry(date: Date(), snapshot: .previewPlaceholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (CraftStockWidgetEntry) -> Void) {
        let snapshot = context.isPreview
            ? CraftStockWidgetSnapshot.previewPlaceholder
            : (CraftStockWidgetSnapshot.load() ?? .previewPlaceholder)
        completion(CraftStockWidgetEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CraftStockWidgetEntry>) -> Void) {
        let currentDate = Date()
        let snapshot = CraftStockWidgetSnapshot.load()
        let entry = CraftStockWidgetEntry(date: currentDate, snapshot: snapshot)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: currentDate) ?? currentDate.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct CraftStockWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: CraftStockWidgetSnapshot?
}

struct CraftStockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: CraftStockWidgetEntry

    private static let scannerURL = URL(string: "craftstock://scanner")!
    private static let lowStockURL = URL(string: "craftstock://inventory?filter=lowStock")!
    private static let expiringURL = URL(string: "craftstock://inventory?filter=expiring")!

    var body: some View {
        switch family {
        case .systemSmall:
            smallWidgetView
        case .systemMedium:
            mediumWidgetView
        case .accessoryCircular:
            accessoryCircularView
        case .accessoryRectangular:
            accessoryRectangularView
        case .accessoryInline:
            accessoryInlineView
        default:
            smallWidgetView
        }
    }

    // MARK: - Home Screen Small

    private var smallWidgetView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Crafto", systemImage: "paintpalette.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)
                    .lineLimit(1)
                Spacer()
            }

            if let snapshot = entry.snapshot, snapshot.isSignedIn {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(snapshot.attentionCount)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(snapshot.attentionCount > 0 ? .orange : .green)
                    Text("Low / Out")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 4) {
                    Image(systemName: "clock.badge.exclamationmark")
                        .font(.caption2)
                        .foregroundStyle(snapshot.totalExpiringAlertCount > 0 ? .red : .secondary)
                    Text("\(snapshot.totalExpiringAlertCount) expiring soon")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                Text("Sign In")
                    .font(.headline)
                Text("Open Crafto to sync inventory alerts.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Link(destination: Self.scannerURL) {
                HStack(spacing: 5) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.caption.weight(.bold))
                    Text("Scan")
                        .font(.caption.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(.blue, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(.white)
            }
        }
        .widgetURL(Self.lowStockURL)
    }

    // MARK: - Home Screen Medium

    private var mediumWidgetView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Crafto Alerts", systemImage: "paintpalette.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)

                if let snapshot = entry.snapshot, snapshot.isSignedIn {
                    HStack(spacing: 8) {
                        Link(destination: Self.lowStockURL) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(snapshot.attentionCount)")
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .foregroundStyle(snapshot.attentionCount > 0 ? .orange : .green)
                                Text("Low Stock")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        Link(destination: Self.expiringURL) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(snapshot.totalExpiringAlertCount)")
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                    .foregroundStyle(snapshot.totalExpiringAlertCount > 0 ? .red : .green)
                                Text("Expiring")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                } else {
                    Text("Sign in to Crafto to view low stock and expiring supplies.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Link(destination: Self.scannerURL) {
                    Label("Scan Barcode", systemImage: "qrcode.viewfinder")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: 165)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Expiring Soon")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                if let snapshot = entry.snapshot, snapshot.isSignedIn {
                    if snapshot.expiringItems.isEmpty && snapshot.urgentStockItems.isEmpty {
                        Spacer()
                        Label("All stocked & fresh", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                        Spacer()
                    } else if snapshot.expiringItems.isEmpty {
                        ForEach(snapshot.urgentStockItems.prefix(3)) { item in
                            widgetItemRow(item: item, trailingText: "\(item.quantity) pcs", color: .orange)
                        }
                        Spacer(minLength: 0)
                    } else {
                        ForEach(snapshot.expiringItems.prefix(3)) { item in
                            widgetItemRow(
                                item: item,
                                trailingText: shortDate(item.expirationDate) ?? (item.expirationStatus ?? "Soon"),
                                color: .red
                            )
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    Spacer()
                    Text("No active studio session")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func widgetItemRow(item: WidgetSupplyItem, trailingText: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(item.name)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(trailingText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Lock Screen Widgets

    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .widgetAccentable()
                Text("\(entry.snapshot?.isSignedIn == true ? (entry.snapshot?.attentionCount ?? 0) : 0)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Text("LOW")
                    .font(.system(size: 8, weight: .bold))
            }
        }
        .widgetURL(Self.scannerURL)
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "paintpalette.fill")
                    .font(.caption2)
                    .widgetAccentable()
                Text("Crafto Stock")
                    .font(.caption2.weight(.bold))
            }

            if let snapshot = entry.snapshot, snapshot.isSignedIn {
                Text("\(snapshot.attentionCount) low stock • \(snapshot.totalExpiringAlertCount) expiring")
                    .font(.caption2)
                    .lineLimit(1)
                if let firstExpiring = snapshot.expiringItems.first {
                    Text("Exp: \(firstExpiring.name)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Tap to scan barcode")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                Text("Open Crafto to sync")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(Self.scannerURL)
    }

    private var accessoryInlineView: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.isSignedIn {
                Label(
                    "\(snapshot.attentionCount) Low • \(snapshot.totalExpiringAlertCount) Exp",
                    systemImage: "paintpalette"
                )
            } else {
                Label("Crafto Inventory", systemImage: "paintpalette")
            }
        }
        .widgetURL(Self.scannerURL)
    }

    private func shortDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

struct CraftStockWidget: Widget {
    let kind: String = "CraftStockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CraftStockTimelineProvider()) { entry in
            CraftStockWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("CraftStock Inventory Alerts")
        .description("View low stock counts, expiring soon items, and jump straight to the barcode scanner.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

#Preview(as: .systemMedium) {
    CraftStockWidget()
} timeline: {
    CraftStockWidgetEntry(date: .now, snapshot: .previewPlaceholder)
}
