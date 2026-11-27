import SwiftUI

@MainActor
final class ActivityLogsViewModel: ObservableObject {
    @Published private(set) var logs: [ActivityLog] = []
    @Published var searchText = ""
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
    }

    var filteredLogs: [ActivityLog] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return logs }
        return logs.filter { log in
            log.action.localizedCaseInsensitiveContains(query)
                || log.performedBy.localizedCaseInsensitiveContains(query)
                || (log.performedByEmail?.localizedCaseInsensitiveContains(query) == true)
                || (log.affectedUserId?.localizedCaseInsensitiveContains(query) == true)
                || (log.details?.localizedCaseInsensitiveContains(query) == true)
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
    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: ActivityLogsViewModel

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: ActivityLogsViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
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
                        description: Text("Administrative actions and security events will appear here.")
                    )
                    .listRowBackground(Color.clear)
                } else {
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
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.screenBackground.ignoresSafeArea())
            .navigationTitle("Activity Logs")
            .searchable(text: $viewModel.searchText, prompt: "Search action, actor, or target")
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 88)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.loadLogs() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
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
}

#Preview {
    ActivityLogsView(sessionManager: .preview(role: .admin))
}
