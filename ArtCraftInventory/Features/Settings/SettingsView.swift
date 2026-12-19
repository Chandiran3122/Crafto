import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @ObservedObject var sessionManager: SessionManager
    let store: SupplyStore?
    @StateObject private var viewModel: SettingsViewModel

    @State private var selectedProfilePhoto: PhotosPickerItem?
    @State private var showingProfilePhotoPicker = false
    @State private var showingPhotoOptions = false

    init(sessionManager: SessionManager, store: SupplyStore? = nil) {
        self.sessionManager = sessionManager
        self.store = store
        _viewModel = StateObject(wrappedValue: SettingsViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        NavigationStack {
            List {
                profileHeaderSection
                userDetailsSection
            }
            .scrollContentBackground(.hidden)
            .glassScreenBackground()
            .liquidGlassScrollEdge()
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        AppSettingsDetailView(
                            sessionManager: sessionManager,
                            store: store,
                            viewModel: viewModel
                        )
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .accessibilityLabel("Settings")
                    }
                }
            }
            .photosPicker(
                isPresented: $showingProfilePhotoPicker,
                selection: $selectedProfilePhoto,
                matching: .images
            )
            .onChange(of: selectedProfilePhoto) { _, newItem in
                guard let newItem else { return }
                Task {
                    await viewModel.updateProfileImage(from: newItem)
                    selectedProfilePhoto = nil
                }
            }
            .confirmationDialog(
                "Profile Photo",
                isPresented: $showingPhotoOptions,
                titleVisibility: .visible
            ) {
                Button("Choose New Photo") {
                    showingProfilePhotoPicker = true
                }
                if viewModel.profileImageData != nil {
                    Button("Remove Photo", role: .destructive) {
                        Task { await viewModel.removeProfileImage() }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert(
                "Profile Photo",
                isPresented: Binding(
                    get: { viewModel.profileImageError != nil },
                    set: { if !$0 { viewModel.profileImageError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.profileImageError ?? "")
            }
        }
    }

    // MARK: - Profile Sections (User Details Only)

    private var profileHeaderSection: some View {
        Section {
            HStack(spacing: 14) {
                Button {
                    if viewModel.profileImageData == nil {
                        showingProfilePhotoPicker = true
                    } else {
                        showingPhotoOptions = true
                    }
                } label: {
                    ProfileAvatarView(
                        imageData: viewModel.profileImageData,
                        initials: viewModel.initials,
                        size: 62,
                        showEditBadge: true,
                        isLoading: viewModel.isUpdatingProfileImage
                    )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isUpdatingProfileImage)
                .accessibilityLabel("Edit Profile Photo")

                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.displayName)
                        .font(.headline)
                    Text(viewModel.studioName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                    Text(viewModel.email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
    }

    private var userDetailsSection: some View {
        Section("User Details") {
            LabeledContent("Full Name", value: viewModel.displayName)
            LabeledContent("Email", value: viewModel.email.isEmpty ? "—" : viewModel.email)
            LabeledContent("Studio / Workspace", value: viewModel.studioName)
            LabeledContent("Account Status", value: viewModel.accountStatusLabel)
            LabeledContent("Sign-In Method", value: viewModel.signInMethodLabel)
            LabeledContent("Member Since", value: viewModel.memberSinceText)
        }
    }
}

private struct ProfileAvatarView: View {
    let imageData: Data?
    let initials: String
    var size: CGFloat = 58
    var showEditBadge: Bool = false
    var isLoading: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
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
            .clipShape(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1)
            )
            .shadow(color: Theme.blueAccent.opacity(0.25), radius: 8, x: 0, y: 4)

            if isLoading {
                ProgressView()
                    .tint(.white)
                    .frame(width: size, height: size)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: size * 0.31, style: .continuous))
            } else if showEditBadge {
                Image(systemName: "camera.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Theme.blueAccent, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 1.5))
                    .offset(x: 4, y: 4)
            }
        }
    }
}

// MARK: - Settings Page (Pushed Inside Profile)

private struct AppSettingsDetailView: View {
    @ObservedObject var sessionManager: SessionManager
    let store: SupplyStore?
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject private var notificationService = InventoryNotificationService.shared

    @AppStorage(SettingsViewModel.defaultMinimumStockKey)
    private var defaultMinimumStock = SettingsViewModel.fallbackDefaultMinimumStock
    @AppStorage(SettingsViewModel.appearanceModeKey)
    private var appearanceModeRaw = AppAppearanceMode.system.rawValue

    private var selectedAppearanceMode: AppAppearanceMode {
        AppAppearanceMode(rawValue: appearanceModeRaw) ?? .system
    }

    @State private var showingEditProfile = false
    @State private var showingChangePassword = false
    @State private var showingPasswordResetSheet = false
    @State private var showingLogoutConfirmation = false
    @State private var reminderStatusMessage: String?
    @State private var showingCSVImporter = false
    @State private var csvImportMessage: String?
    @State private var csvImportError: String?

    private var clampedDefaultMinimumStock: Binding<Int> {
        Binding(
            get: { SettingsViewModel.normalizedDefaultMinimumStock(defaultMinimumStock) },
            set: { newValue in
                defaultMinimumStock = min(
                    max(newValue, SettingsViewModel.minimumDefaultStockLimit),
                    SettingsViewModel.maximumDefaultStockLimit
                )
            }
        )
    }

    var body: some View {
        List {
            accountManagementSection
            appearanceSection
            securitySection
            if let store, !viewModel.isAdmin {
                inventoryPreferencesSection
                notificationsSection(store: store)
                inventoryDataSection(store: store)
            }
            aboutSection
            logoutSection
        }
        .scrollContentBackground(.hidden)
        .glassScreenBackground()
        .liquidGlassScrollEdge()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            defaultMinimumStock = SettingsViewModel.normalizedDefaultMinimumStock(defaultMinimumStock)
        }
        .task {
            await notificationService.refreshAuthorizationStatus()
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
        .confirmationDialog(
            "Log Out of Crafto?",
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
        .fileImporter(
            isPresented: $showingCSVImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { result in
            handleCSVImport(result: result)
        }
        .alert(
            "CSV Import",
            isPresented: Binding(
                get: { csvImportMessage != nil || csvImportError != nil },
                set: {
                    if !$0 {
                        csvImportMessage = nil
                        csvImportError = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(csvImportError ?? csvImportMessage ?? "")
        }
    }

    private var accountManagementSection: some View {
        Section {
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
                LabeledContent("Sign-In Method", value: viewModel.signInMethodLabel)

                Button {
                    showingPasswordResetSheet = true
                } label: {
                    Label("Set / Reset Password via Email", systemImage: "envelope.badge.shield.half.filled")
                }
            }
        } header: {
            Text("Account & Profile")
        } footer: {
            Text("Full name and studio name are limited to 2–60 characters. Email and account status are read-only.")
        }
    }

    private var appearanceSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Theme Mode", systemImage: selectedAppearanceMode.icon)
                    Spacer()
                    Text(selectedAppearanceMode.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                }

                Picker("Theme Mode", selection: $appearanceModeRaw) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Appearance")
        } footer: {
            Text("Switch between Light Mode, Dark Mode, or your device's System appearance.")
        }
    }

    private var securitySection: some View {
        Section {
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
        } header: {
            Text("Security & Session")
        } footer: {
            Text(viewModel.isBiometricAvailable
                 ? "Passwords require 6–128 characters with at least one letter and one number, and cannot reuse the current password."
                 : "Biometric unlock requires Face ID or Touch ID on a supported device.")
        }
    }

    private var inventoryPreferencesSection: some View {
        Section {
            Stepper(
                value: clampedDefaultMinimumStock,
                in: SettingsViewModel.minimumDefaultStockLimit...SettingsViewModel.maximumDefaultStockLimit
            ) {
                HStack {
                    Label("Default Minimum Stock", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text("\(clampedDefaultMinimumStock.wrappedValue) pcs")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                }
            }

            LabeledContent("Duplicate Product Guard", value: "Enforced")
        } header: {
            Text("Inventory Constraints")
        } footer: {
            Text("Default minimum stock applies to newly created products (1–100 pcs). Duplicate product entries by name, SKU, or barcode are automatically blocked.")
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
                EmptyView()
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
            Text("Alerts require system notification permission and notify you when supplies hit minimum stock, approach expiration, or at your morning digest time.")
        }
    }

    private func inventoryDataSection(store: SupplyStore) -> some View {
        Section {
            if store.supplies.isEmpty {
                HStack {
                    Label("Export My Inventory (Excel)", systemImage: "tablecells.badge.ellipsis")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Empty")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                ShareLink(
                    item: store.excelExportDocument,
                    subject: Text("Crafto Personal Inventory Export (Excel)"),
                    preview: SharePreview("Crafto_Inventory.xlsx", icon: Image(systemName: "tablecells.fill"))
                ) {
                    HStack {
                        Label("Export My Inventory (Excel)", systemImage: "tablecells.badge.ellipsis")
                        Spacer()
                        Text("\(store.supplies.count) items")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Button {
                showingCSVImporter = true
            } label: {
                Label("Import Supplies (CSV)", systemImage: "square.and.arrow.down.on.square")
            }

            if let csvImportMessage {
                Text(csvImportMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.blueAccent)
            }
        } header: {
            Text("Personal Inventory Data")
        } footer: {
            Text(store.supplies.isEmpty
                 ? "Add at least one product before exporting to Excel. CSV import skips duplicate products automatically."
                 : "Export your catalog to Excel (.xlsx) or bulk-onboard unique supplies from a CSV spreadsheet.")
        }
    }

    private func handleCSVImport(result: Result<[URL], Error>) {
        guard let store else { return }
        do {
            let urls = try result.get()
            guard let url = urls.first else { return }
            let parsed = try CSVImportService.parseSupplies(fromFileAt: url)
            let batchResult = store.importSuppliesWithReport(parsed.supplies)
            let totalDuplicates = parsed.duplicateRows + batchResult.duplicateCount
            let invalidRows = max(0, parsed.skippedRows - parsed.duplicateRows)

            if batchResult.importedCount == 0 {
                if totalDuplicates > 0 {
                    csvImportMessage = "No new products added — \(totalDuplicates) duplicate\(totalDuplicates == 1 ? "" : "s") already exist\(totalDuplicates == 1 ? "s" : "") in your inventory."
                } else {
                    csvImportError = parsed.warnings.first ?? "No valid supply rows were found in the selected CSV file."
                }
            } else {
                var notes: [String] = []
                if totalDuplicates > 0 {
                    notes.append("\(totalDuplicates) duplicate\(totalDuplicates == 1 ? "" : "s") skipped")
                }
                if invalidRows > 0 {
                    notes.append("\(invalidRows) invalid row\(invalidRows == 1 ? "" : "s") skipped")
                }
                let itemWord = batchResult.importedCount == 1 ? "supply" : "supplies"
                if notes.isEmpty {
                    csvImportMessage = "Successfully imported \(batchResult.importedCount) \(itemWord)."
                } else {
                    csvImportMessage = "Imported \(batchResult.importedCount) \(itemWord) (\(notes.joined(separator: ", ")))."
                }
            }
        } catch {
            csvImportError = error.localizedDescription
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Application", value: "Crafto")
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

// MARK: - Edit Profile Sheet (Email & Account Status are read-only; length constraints enforced)

private struct EditProfileSheet: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var fullName: String
    @State private var studioName: String
    @State private var pendingImageData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isLoadingPhoto = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private let originalFullName: String
    private let originalStudioName: String
    private let originalImageData: Data?

    init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
        let initialFullName = viewModel.currentUser?.fullName ?? ""
        let initialStudioName = viewModel.currentUser?.studioName ?? ""
        let initialImageData = viewModel.currentUser?.profileImageData
        self.originalFullName = initialFullName.trimmed
        self.originalStudioName = initialStudioName.trimmed
        self.originalImageData = initialImageData
        _fullName = State(initialValue: initialFullName)
        _studioName = State(initialValue: initialStudioName)
        _pendingImageData = State(initialValue: initialImageData)
    }

    private var liveValidationError: CredentialValidationError? {
        CredentialValidator.validateProfileUpdate(fullName: fullName, studioName: studioName)
    }

    private var hasTextChanges: Bool {
        fullName.trimmed != originalFullName || studioName.trimmed != originalStudioName
    }

    private var hasImageChange: Bool {
        pendingImageData != originalImageData
    }

    private var hasUnsavedChanges: Bool {
        hasTextChanges || hasImageChange
    }

    private var canSave: Bool {
        !isSaving && !isLoadingPhoto && hasUnsavedChanges && liveValidationError == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Photo") {
                    HStack(spacing: 16) {
                        ProfileAvatarView(
                            imageData: pendingImageData,
                            initials: viewModel.initials,
                            size: 60,
                            showEditBadge: false,
                            isLoading: isLoadingPhoto
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label(
                                    pendingImageData == nil ? "Choose Photo" : "Change Photo",
                                    systemImage: "photo.on.rectangle.angled"
                                )
                                .font(.subheadline.weight(.semibold))
                            }

                            if pendingImageData != nil {
                                Button(role: .destructive) {
                                    pendingImageData = nil
                                } label: {
                                    Label("Remove Photo", systemImage: "trash")
                                        .font(.caption.weight(.medium))
                                }
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Full Name", text: $fullName)
                            .textContentType(.name)
                        HStack {
                            Text("Required • \(CredentialValidator.minimumFullNameLength)–\(CredentialValidator.maximumFullNameLength) characters")
                            Spacer()
                            Text("\(fullName.trimmed.count)/\(CredentialValidator.maximumFullNameLength)")
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Studio / Workspace Name (Optional)", text: $studioName)
                            .textContentType(.organizationName)
                        HStack {
                            Text("Optional, or \(CredentialValidator.minimumStudioNameLength)–\(CredentialValidator.maximumStudioNameLength) characters")
                            Spacer()
                            Text("\(studioName.trimmed.count)/\(CredentialValidator.maximumStudioNameLength)")
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Editable Profile Details")
                }

                Section {
                    if let email = viewModel.currentUser?.email {
                        LabeledContent("Email", value: email)
                    }
                    LabeledContent("Account Status", value: viewModel.accountStatusLabel)
                } header: {
                    Text("Account Identity (Read-Only)")
                } footer: {
                    Text("Email and account status cannot be modified from profile settings.")
                }

                if let validationMessage = errorMessage ?? (hasTextChanges ? liveValidationError?.errorDescription : nil) {
                    Section {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .glassModalFormBackground()
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await loadSelectedPhoto(newItem)
                    selectedPhotoItem = nil
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }

    private func loadSelectedPhoto(_ item: PhotosPickerItem) async {
        isLoadingPhoto = true
        errorMessage = nil
        defer { isLoadingPhoto = false }

        do {
            guard let rawData = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: rawData),
                  let compressed = SettingsViewModel.compressedAvatarJPEGData(from: image) else {
                errorMessage = "Unable to load the selected image."
                return
            }
            pendingImageData = compressed
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            if hasTextChanges {
                try await viewModel.updateProfile(fullName: fullName, studioName: studioName)
            }
            if hasImageChange {
                try await viewModel.updateProfileImageData(pendingImageData)
            }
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

    private var hasValidLength: Bool {
        newPassword.count >= CredentialValidator.minimumPasswordLength &&
        newPassword.count <= CredentialValidator.maximumPasswordLength
    }

    private var hasLetterAndNumber: Bool {
        newPassword.contains(where: \.isLetter) && newPassword.contains(where: \.isNumber)
    }

    private var differsFromCurrent: Bool {
        !newPassword.isEmpty && newPassword != currentPassword
    }

    private var matchesConfirmation: Bool {
        !confirmPassword.isEmpty && newPassword == confirmPassword
    }

    private var canUpdatePassword: Bool {
        !isSaving &&
        !isSendingReset &&
        !currentPassword.isEmpty &&
        CredentialValidator.validatePasswordChange(
            currentPassword: currentPassword,
            newPassword: newPassword,
            confirmation: confirmPassword
        ) == nil
    }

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

                Section("Password Constraints") {
                    constraintRow(
                        "6–128 characters",
                        satisfied: hasValidLength
                    )
                    constraintRow(
                        "Includes at least 1 letter and 1 number",
                        satisfied: hasLetterAndNumber
                    )
                    constraintRow(
                        "Different from current password",
                        satisfied: differsFromCurrent
                    )
                    constraintRow(
                        "Matches password confirmation",
                        satisfied: matchesConfirmation
                    )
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
            .glassModalFormBackground()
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
                    .disabled(!canUpdatePassword)
                }
            }
        }
    }

    private func constraintRow(_ title: String, satisfied: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: satisfied ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(satisfied ? Theme.teal : .secondary)
                .font(.caption)
            Text(title)
                .font(.caption)
                .foregroundStyle(satisfied ? .primary : .secondary)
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
                    LabeledContent("Sign-In Method", value: viewModel.signInMethodLabel)
                } header: {
                    Text("Verify via Email")
                } footer: {
                    Text("If you forgot your current password or want to sign in with Email and Password, send a reset link to your account email address. Opening the link verifies your email and lets you set a new password.")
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
            .glassModalFormBackground()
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
            confirmationMessage = "Password reset email sent to \(sentEmail). Check your email inbox and open the link to verify and set a new password."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    SettingsView(sessionManager: .preview(), store: .preview)
}
