import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @ObservedObject var sessionManager: SessionManager
    let store: SupplyStore?
    @StateObject private var viewModel: SettingsViewModel
    @ObservedObject private var notificationService = InventoryNotificationService.shared

    @State private var showingEditProfile = false
    @State private var showingChangePassword = false
    @State private var showingPasswordResetSheet = false
    @State private var showingLogoutConfirmation = false
    @State private var reminderStatusMessage: String?

    init(sessionManager: SessionManager, store: SupplyStore? = nil) {
        self.sessionManager = sessionManager
        self.store = store
        _viewModel = StateObject(wrappedValue: SettingsViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            List {
                profileHeaderSection
                accountManagementSection
                securitySection
                if let store, !viewModel.isAdmin {
                    notificationsSection(store: store)
                    inventoryDataSection(store: store)
                }
                aboutSection
                logoutSection
            }
            .scrollContentBackground(.hidden)
            .glassScreenBackground()
            .navigationTitle("Profile")
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 88)
            }
            .sheet(isPresented: $showingEditProfile) {
                EditProfileSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showingChangePassword) {
                ChangePasswordSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showingPasswordResetSheet) {
                ResetPasswordViaEmailSheet(viewModel: viewModel)
            }
            .task {
                await notificationService.refreshAuthorizationStatus()
            }
            .confirmationDialog(
                "Log Out of CraftStock?",
                isPresented: $showingLogoutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Log Out", role: .destructive) {
                    viewModel.logout()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Clears your active session and returns to the Login screen.")
            }
        }
    }

    // MARK: - Sections

    private var profileHeaderSection: some View {
        Section {
            HStack(spacing: 14) {
                Text(viewModel.initials)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Theme.primaryGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: Theme.blueAccent.opacity(0.25), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.displayName)
                        .font(.headline)
                    Text(viewModel.roleTag)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(viewModel.isAdmin ? Theme.purpleAccent : Theme.blueAccent)
                    Text("\(viewModel.studioName) • \(viewModel.email)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
    }

    private var accountManagementSection: some View {
        Section("Account Management") {
            Button {
                showingEditProfile = true
            } label: {
                Label("Edit Profile Details", systemImage: "person.crop.circle.badge.checkmark")
            }

            if viewModel.canChangePassword {
                Button {
                    showingChangePassword = true
                } label: {
                    Label("Change Password", systemImage: "key.fill")
                }
            } else {
                LabeledContent("Sign-In Method", value: "Google")

                Button {
                    showingPasswordResetSheet = true
                } label: {
                    Label("Set / Reset Password via Email", systemImage: "envelope.badge.shield.half.filled")
                }
            }

            if let role = viewModel.currentUser?.role {
                LabeledContent("Assigned Role", value: role.displayName)
            }
        }
    }

    private var securitySection: some View {
        Section("Security & Preferences") {
            if viewModel.isBiometricAvailable {
                Toggle(isOn: $sessionManager.biometricsEnabled) {
                    Label("Unlock with \(viewModel.biometricName)", systemImage: viewModel.biometricIcon)
                }
            }

            Toggle(isOn: $sessionManager.autoLockOnBackground) {
                Label("Auto-Lock When App Closes", systemImage: "lock.shield.fill")
            }

            Button {
                viewModel.lockNow()
            } label: {
                Label("Lock Screen Now", systemImage: "lock.fill")
            }
        }
    }

    private func notificationsSection(store: SupplyStore) -> some View {
        Section {
            Toggle(isOn: $notificationService.lowStockAlertsEnabled) {
                Label("Low-Stock Push Alerts", systemImage: "bell.badge.fill")
            }
            .onChange(of: notificationService.lowStockAlertsEnabled) { _, enabled in
                if enabled {
                    Task {
                        _ = await notificationService.requestPermissionIfNeeded()
                        notificationService.syncScheduledReminders(for: store.supplies)
                    }
                }
            }

            Toggle(isOn: $notificationService.expirationAlertsEnabled) {
                Label("Expiration & Shelf-Life Alerts", systemImage: "hourglass.badge.plus")
            }
            .onChange(of: notificationService.expirationAlertsEnabled) { _, enabled in
                if enabled {
                    Task {
                        _ = await notificationService.requestPermissionIfNeeded()
                        notificationService.syncScheduledReminders(for: store.supplies)
                    }
                }
            }

            Picker("Morning Restock Digest", selection: $notificationService.restockDigestFrequency) {
                ForEach(RestockDigestFrequency.allCases) { frequency in
                    Text(frequency.rawValue).tag(frequency)
                }
            }
            .onChange(of: notificationService.restockDigestFrequency) { _, frequency in
                if frequency != .off {
                    Task {
                        _ = await notificationService.requestPermissionIfNeeded()
                        notificationService.syncScheduledReminders(for: store.supplies)
                    }
                }
            }

            if notificationService.restockDigestFrequency != .off {
                DatePicker(
                    "Morning Reminder Time",
                    selection: $notificationService.digestTimeDate,
                    displayedComponents: .hourAndMinute
                )
            }

            switch notificationService.authorizationStatus {
            case .notDetermined:
                Button {
                    Task {
                        let granted = await notificationService.requestPermissionIfNeeded()
                        notificationService.syncScheduledReminders(for: store.supplies)
                        reminderStatusMessage = granted
                            ? "Notifications enabled."
                            : "Permission was not granted."
                    }
                } label: {
                    Label("Allow Push Notifications", systemImage: "bell.fill")
                }
            case .denied:
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Notifications Disabled — Open Settings", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            case .authorized, .provisional, .ephemeral:
                Button {
                    Task {
                        let sent = await notificationService.sendTestNotification()
                        reminderStatusMessage = sent
                            ? "Test reminder scheduled in 2 seconds."
                            : "Unable to schedule notification."
                    }
                } label: {
                    Label("Send Test Reminder", systemImage: "paperplane.fill")
                }
            @unknown default:
                EmptyView()
            }

            if let reminderStatusMessage {
                Text(reminderStatusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Reminders & Alerts")
        } footer: {
            Text("Alerts notify you when supplies drop to or below minimum stock, when shelf-life dates approach, or in a morning restock digest.")
        }
    }

    private func inventoryDataSection(store: SupplyStore) -> some View {
        Section("Personal Inventory Data") {
            ShareLink(
                item: store.excelExportDocument,
                subject: Text("CraftStock Personal Inventory Export (Excel)"),
                preview: SharePreview("CraftStock_Inventory.xlsx", icon: Image(systemName: "tablecells.fill"))
            ) {
                Label("Export My Inventory (Excel)", systemImage: "tablecells.badge.ellipsis")
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Application", value: "CraftStock")
            LabeledContent("Workspace", value: viewModel.studioName)
            LabeledContent("Version", value: viewModel.appVersion)
        }
    }

    private var logoutSection: some View {
        Section {
            Button(role: .destructive) {
                showingLogoutConfirmation = true
            } label: {
                HStack {
                    Spacer()
                    Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.headline)
                    Spacer()
                }
            }
        }
    }
}

// MARK: - Edit Profile Sheet (Role cannot be modified)

private struct EditProfileSheet: View {
    let viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var fullName: String
    @State private var studioName: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
        _fullName = State(initialValue: viewModel.currentUser?.fullName ?? "")
        _studioName = State(initialValue: viewModel.currentUser?.studioName ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Information") {
                    TextField("Full Name", text: $fullName)
                        .textContentType(.name)
                    TextField("Studio / Workspace Name", text: $studioName)
                        .textContentType(.organizationName)
                    if let email = viewModel.currentUser?.email {
                        LabeledContent("Email", value: email)
                    }
                    if let role = viewModel.currentUser?.role {
                        LabeledContent("Role", value: role.displayName)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .fontWeight(.semibold)
                    .disabled(isSaving)
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            try await viewModel.updateProfile(fullName: fullName, studioName: studioName)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Change Password Sheet

private struct ChangePasswordSheet: View {
    let viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isSaving = false
    @State private var isSendingReset = false
    @State private var errorMessage: String?
    @State private var resetConfirmationMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Verify & Update Password") {
                    SecureField("Current Password", text: $currentPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.password)
                    SecureField("New Password (min 6 chars, letter + number)", text: $newPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.newPassword)
                    SecureField("Confirm New Password", text: $confirmPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.newPassword)
                }

                Section {
                    Button {
                        Task { await sendResetLink() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSendingReset {
                                ProgressView()
                            }
                            Label("Reset Password via Email", systemImage: "envelope.badge.shield.half.filled")
                        }
                    }
                    .disabled(isSaving || isSendingReset)
                } header: {
                    Text("Forgot Current Password?")
                } footer: {
                    Text("We will send a verification and password reset link to \(viewModel.email) so you can reset your password without your current password.")
                }

                if let resetConfirmationMessage {
                    Section {
                        Text(resetConfirmationMessage)
                            .foregroundStyle(.green)
                            .font(.footnote)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Change Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Update") {
                        Task { await update() }
                    }
                    .fontWeight(.semibold)
                    .disabled(isSaving || isSendingReset)
                }
            }
        }
    }

    private func update() async {
        isSaving = true
        errorMessage = nil
        resetConfirmationMessage = nil
        defer { isSaving = false }

        do {
            try await viewModel.changePassword(
                currentPassword: currentPassword,
                newPassword: newPassword,
                confirmation: confirmPassword
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sendResetLink() async {
        isSendingReset = true
        errorMessage = nil
        resetConfirmationMessage = nil
        defer { isSendingReset = false }

        do {
            let sentEmail = try await viewModel.sendPasswordResetEmail()
            resetConfirmationMessage = "Password reset link sent to \(sentEmail). Open the link in your email to verify and set a new password."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Reset Password via Email Sheet

private struct ResetPasswordViaEmailSheet: View {
    let viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isSending = false
    @State private var confirmationMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Account Email", value: viewModel.email)
                    LabeledContent("Sign-In Method", value: "Google")
                } header: {
                    Text("Verify via Email")
                } footer: {
                    Text("If you forgot your current password or want to sign in with Email and Password, send a reset link to your Gmail address. Opening the link verifies your email and lets you set a new password.")
                }

                Section {
                    Button {
                        Task { await sendResetEmail() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSending {
                                ProgressView()
                            }
                            Label("Send Password Reset Email", systemImage: "paperplane.fill")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(isSending)
                }

                if let confirmationMessage {
                    Section {
                        Text(confirmationMessage)
                            .foregroundStyle(.green)
                            .font(.footnote)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Reset Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func sendResetEmail() async {
        isSending = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSending = false }

        do {
            let sentEmail = try await viewModel.sendPasswordResetEmail()
            confirmationMessage = "Password reset email sent to \(sentEmail). Check your Gmail inbox and open the link to verify and set a new password."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    SettingsView(sessionManager: .preview(), store: .preview)
}
