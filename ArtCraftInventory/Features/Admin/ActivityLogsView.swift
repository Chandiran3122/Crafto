import SwiftUI

enum ActivityDateRangeFilter: String, CaseIterable, Identifiable {
    case allTime = "All Dates"
    case last24Hours = "Last 24h"
    case last7Days = "Last 7 Days"
    case last30Days = "Last 30 Days"
    case custom = "Custom Range"

    var id: String { rawValue }
}

@MainActor
final class ActivityLogsViewModel: ObservableObject {
    @Published private(set) var logs: [ActivityLog] = []
    @Published var searchText = ""
    @Published var selectedActionFilter: String?
    @Published var selectedDateRange: ActivityDateRangeFilter = .allTime
    @Published var customStartDate: Date
    @Published var customEndDate: Date
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let sessionManager: SessionManager
    private let adminService: AdminServicing
    private let permissionService: PermissionService

    init(
        sessionManager: SessionManager,
        adminService: AdminServicing? = nil,
        permissionService: PermissionService = PermissionService()
    ) {
        self.sessionManager = sessionManager
        self.adminService = adminService ?? AdminService(permissionService: permissionService)
        self.permissionService = permissionService
        let now = Date()
        self.customEndDate = now
        self.customStartDate = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
    }

    var availableActions: [String] {
        Array(Set(logs.map(\.action))).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    var hasActiveFilters: Bool {
        selectedActionFilter != nil
            || selectedDateRange != .allTime
            || !searchText.trimmed.isEmpty
    }

    var filteredLogs: [ActivityLog] {
        filteredLogs(referenceDate: Date())
    }

    func filteredLogs(referenceDate: Date = Date(), calendar: Calendar = .current) -> [ActivityLog] {
        let query = searchText.trimmed
        return logs.filter { log in
            if let selectedActionFilter, log.action != selectedActionFilter {
                return false
            }

            if !matchesDateRange(log.timestamp, referenceDate: referenceDate, calendar: calendar) {
                return false
            }

            guard !query.isEmpty else { return true }
            return log.action.localizedCaseInsensitiveContains(query)
                || log.performedBy.localizedCaseInsensitiveContains(query)
                || (log.performedByEmail?.localizedCaseInsensitiveContains(query) == true)
                || (log.affectedUserId?.localizedCaseInsensitiveContains(query) == true)
                || (log.details?.localizedCaseInsensitiveContains(query) == true)
        }
    }

    func clearFilters() {
        selectedActionFilter = nil
        selectedDateRange = .allTime
        searchText = ""
    }

    func exportFilteredLogsURL() throws -> URL {
        try ExcelExportService.writeActivityLogsWorkbookFile(logs: filteredLogs)
    }

    private func matchesDateRange(
        _ timestamp: Date,
        referenceDate: Date,
        calendar: Calendar
    ) -> Bool {
        switch selectedDateRange {
        case .allTime:
            return true
        case .last24Hours:
            let cutoff = referenceDate.addingTimeInterval(-86_400)
            return timestamp >= cutoff
        case .last7Days:
            let cutoff = calendar.date(byAdding: .day, value: -7, to: referenceDate) ?? referenceDate
            return timestamp >= cutoff
        case .last30Days:
            let cutoff = calendar.date(byAdding: .day, value: -30, to: referenceDate) ?? referenceDate
            return timestamp >= cutoff
        case .custom:
            let lowerBound = calendar.startOfDay(for: min(customStartDate, customEndDate))
            let upperDayStart = calendar.startOfDay(for: max(customStartDate, customEndDate))
            let upperBound = calendar.date(byAdding: .day, value: 1, to: upperDayStart) ?? upperDayStart
            return timestamp >= lowerBound && timestamp < upperBound
        }
    }

    func loadLogs() async {
        do {
            let actor = try permissionService.requireAdmin(sessionManager.currentUser)
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }
            logs = try await adminService.fetchActivityLogs(actor: actor, limit: 100)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ActivityLogsView: View {
    private struct SharePayload: Identifiable {
        let id = UUID()
        let url: URL
        let subject: String
    }

    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: ActivityLogsViewModel
    @State private var sharePayload: SharePayload?
    @State private var showingCustomDateSheet = false

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: ActivityLogsViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                filtersHeaderBar

                List {
                    if viewModel.isLoading && viewModel.logs.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading activity logs...")
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    } else if viewModel.filteredLogs.isEmpty {
                        ContentUnavailableView(
                            "No Activity Logs",
                            systemImage: "list.bullet.rectangle",
                            description: Text("No administrative or security events match your current filters.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        Section {
                            ForEach(viewModel.filteredLogs) { log in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Label(log.action, systemImage: "shield.lefthalf.filled")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.blueAccent)
                                        Spacer()
                                        Text(log.timestamp.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    if let details = log.details, !details.isEmpty {
                                        Text(details)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                    }

                                    HStack(spacing: 12) {
                                        Text("By: \(log.performedByEmail ?? log.performedBy)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)

                                        if let target = log.affectedUserId, !target.isEmpty {
                                            Text("User: \(target)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        } header: {
                            Text("Showing \(viewModel.filteredLogs.count) of \(viewModel.logs.count) events")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .liquidGlassScrollEdge()
            }
            .glassScreenBackground()
            .navigationTitle("Activity Logs")
            .searchable(text: $viewModel.searchText, prompt: "Search action, actor, or target")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        exportLogs()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(viewModel.filteredLogs.isEmpty)
                    .accessibilityLabel("Export Activity Logs (.xlsx)")

                    Button {
                        Task { await viewModel.loadLogs() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                    .accessibilityLabel("Refresh Activity Logs")
                }
            }
            .sheet(item: $sharePayload) { payload in
                ActivityShareSheet(fileURL: payload.url, subject: payload.subject)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingCustomDateSheet) {
                customDateRangeSheet
            }
            .task {
                await viewModel.loadLogs()
            }
            .refreshable {
                await viewModel.loadLogs()
            }
            .alert(
                "Activity Logs",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { viewModel.errorMessage = nil }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var filtersHeaderBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainerView(spacing: 8) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(ActivityDateRangeFilter.allCases) { range in
                            Button {
                                viewModel.selectedDateRange = range
                                if range == .custom {
                                    showingCustomDateSheet = true
                                }
                            } label: {
                                Label(
                                    range.rawValue,
                                    systemImage: viewModel.selectedDateRange == range ? "checkmark" : "calendar"
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.caption2.weight(.semibold))
                            Text(dateRangeChipTitle)
                                .font(.caption.weight(.semibold))
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                        }
                        .foregroundStyle(viewModel.selectedDateRange == .allTime ? Color.primary : Color.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            viewModel.selectedDateRange == .allTime
                                ? Color.secondary.opacity(0.12)
                                : Theme.blueAccent,
                            in: Capsule()
                        )
                    }

                    FilterChip(
                        title: "All Actions",
                        isSelected: viewModel.selectedActionFilter == nil
                    ) {
                        viewModel.selectedActionFilter = nil
                    }

                    ForEach(viewModel.availableActions, id: \.self) { action in
                        FilterChip(
                            title: action,
                            isSelected: viewModel.selectedActionFilter == action
                        ) {
                            viewModel.selectedActionFilter = action
                        }
                    }

                    if viewModel.hasActiveFilters {
                        Button("Reset") {
                            viewModel.clearFilters()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
    }

    private var dateRangeChipTitle: String {
        if viewModel.selectedDateRange == .custom {
            let formatter = DateFormatter()
            formatter.locale = .appEnglish
            formatter.dateFormat = "MMM d"
            return "\(formatter.string(from: viewModel.customStartDate))–\(formatter.string(from: viewModel.customEndDate))"
        }
        return viewModel.selectedDateRange.rawValue
    }

    private var customDateRangeSheet: some View {
        NavigationStack {
            Form {
                Section("Date Window") {
                    DatePicker("From", selection: $viewModel.customStartDate, displayedComponents: .date)
                    DatePicker("To", selection: $viewModel.customEndDate, displayedComponents: .date)
                }
            }
            .navigationTitle("Custom Date Range")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        viewModel.selectedDateRange = .custom
                        showingCustomDateSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func exportLogs() {
        do {
            let url = try viewModel.exportFilteredLogsURL()
            sharePayload = SharePayload(
                url: url,
                subject: "CraftStock Activity Audit Report (\(viewModel.filteredLogs.count) events)"
            )
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    ActivityLogsView(sessionManager: .preview(role: .admin))
}
