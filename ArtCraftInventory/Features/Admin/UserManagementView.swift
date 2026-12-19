import SwiftUI
import UIKit

struct UserManagementView: View {
    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: UserManagementViewModel

    @State private var selectedUser: AppUser?
    @State private var userToDelete: AppUser?

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: UserManagementViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                statusFilterBar

                List {
                    if viewModel.isLoading && viewModel.users.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Loading users...")
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    } else if viewModel.filteredUsers.isEmpty {
                        ContentUnavailableView(
                            "No Matching Users",
                            systemImage: "person.2.slash",
                            description: Text("Try adjusting your search or account status filter.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(viewModel.filteredUsers) { user in
                            userRow(user)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedUser = user
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if viewModel.canDelete(for: user) {
                                        Button(role: .destructive) {
                                            userToDelete = user
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }

                                    if viewModel.canToggleStatus(for: user) {
                                        Button {
                                            Task { await viewModel.toggleStatus(for: user) }
                                        } label: {
                                            Label(
                                                user.isActive ? "Deactivate" : "Activate",
                                                systemImage: user.isActive ? "person.fill.xmark" : "person.fill.checkmark"
                                            )
                                        }
                                        .tint(user.isActive ? .orange : .green)
                                    }
                                }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .liquidGlassScrollEdge()
            }
            .glassScreenBackground()
            .navigationTitle("User Management")
            .searchable(text: $viewModel.searchText, prompt: "Search name, email, or role")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.loadUsers() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .task {
                await viewModel.loadUsers()
            }
            .refreshable {
                await viewModel.loadUsers()
            }
            .sheet(item: $selectedUser) { user in
                UserDetailSheet(
                    user: user,
                    profileImageData: resolvedProfileImageData(for: user),
                    canToggle: viewModel.canToggleStatus(for: user),
                    canDelete: viewModel.canDelete(for: user),
                    onToggleStatus: {
                        Task {
                            await viewModel.toggleStatus(for: user)
                            selectedUser = nil
                        }
                    },
                    onDelete: {
                        selectedUser = nil
                        userToDelete = user
                    }
                )
            }
            .confirmationDialog(
                "Delete User Account?",
                isPresented: Binding(
                    get: { userToDelete != nil },
                    set: { if !$0 { userToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = userToDelete {
                    Button("Delete \(target.email)", role: .destructive) {
                        Task {
                            await viewModel.deleteUser(target)
                            userToDelete = nil
                        }
                    }
                }
                Button("Cancel", role: .cancel) { userToDelete = nil }
            } message: {
                Text("Deletes the user's Authentication account and Firestore profile via the backend Admin SDK.")
            }
            .alert(
                "User Management",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil || viewModel.actionNotice != nil },
                    set: {
                        if !$0 {
                            viewModel.errorMessage = nil
                            viewModel.actionNotice = nil
                        }
                    }
                )
            ) {
                Button("OK", role: .cancel) {
                    viewModel.errorMessage = nil
                    viewModel.actionNotice = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? viewModel.actionNotice ?? "")
            }
        }
    }

    private var statusFilterBar: some View {
        Picker("Status", selection: $viewModel.statusFilter) {
            ForEach(UserManagementViewModel.StatusFilter.allCases) { filter in
                Text(filter.rawValue).tag(filter)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func resolvedProfileImageData(for user: AppUser) -> Data? {
        if user.uid == sessionManager.currentUser?.uid {
            return sessionManager.currentUser?.profileImageData
        }
        return user.profileImageData
    }

    private func userRow(_ user: AppUser) -> some View {
        HStack(spacing: 12) {
            UserAvatarView(
                imageData: resolvedProfileImageData(for: user),
                initials: user.initials,
                size: 44
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(user.fullName)
                        .font(.subheadline.weight(.semibold))
                    if user.uid == sessionManager.currentUser?.uid {
                        Text("You")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.blueAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.lavenderSurface, in: Capsule())
                    }
                }
                Text(user.email)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(user.role.displayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(user.role == .admin ? Theme.purpleAccent : Theme.blueAccent)
                Text(user.accountStatus.displayName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(user.isActive ? StockStatus.inStock.tint : StockStatus.outOfStock.tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (user.isActive ? StockStatus.inStock.tint : StockStatus.outOfStock.tint).opacity(0.12),
                        in: Capsule()
                    )
            }
        }
        .padding(.vertical, 4)
    }
}

struct UserAvatarView: View {
    let imageData: Data?
    let initials: String
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(initials)
                    .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.primaryGradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle()
                .strokeBorder(.white.opacity(0.4), lineWidth: 1)
        )
    }
}

private struct UserDetailSheet: View {
    let user: AppUser
    let profileImageData: Data?
    let canToggle: Bool
    let canDelete: Bool
    let onToggleStatus: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            UserAvatarView(
                                imageData: profileImageData,
                                initials: user.initials,
                                size: 72
                            )
                            Text(user.fullName)
                                .font(.headline)
                            Text(user.email)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }

                Section("Profile Details") {
                    LabeledContent("Full Name", value: user.fullName)
                    LabeledContent("Email", value: user.email)
                    LabeledContent("UID", value: user.uid)
                    LabeledContent("Role", value: user.role.displayName)
                    LabeledContent("Account Status", value: user.accountStatus.displayName)
                    LabeledContent("Registered", value: user.createdAt.englishFormatted(date: .abbreviated, time: .shortened))
                }

                if canToggle || canDelete {
                    Section("Administrative Actions") {
                        if canToggle {
                            Button {
                                onToggleStatus()
                            } label: {
                                Label(
                                    user.isActive ? "Deactivate Account" : "Activate Account",
                                    systemImage: user.isActive ? "person.fill.xmark" : "person.fill.checkmark"
                                )
                                .foregroundStyle(user.isActive ? .orange : .green)
                            }
                        }

                        if canDelete {
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label("Delete Account", systemImage: "trash.fill")
                            }
                        }
                    }
                }
            }
            .glassModalFormBackground()
            .navigationTitle("User Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    UserManagementView(sessionManager: .preview(role: .admin))
}
