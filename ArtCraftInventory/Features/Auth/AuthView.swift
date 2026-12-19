import SwiftUI

struct AuthView: View {
    @ObservedObject var sessionManager: SessionManager
    @StateObject private var viewModel: AuthenticationViewModel
    @State private var showingForgotPasswordSheet = false
    @Namespace private var modeNamespace

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        _viewModel = StateObject(wrappedValue: AuthenticationViewModel(sessionManager: sessionManager))
    }

    var body: some View {
        ZStack {
            GlassBackdropView()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    heroHeader

                    if !viewModel.isFirebaseConfigured {
                        firebaseConfigurationBanner
                    }

                    modePicker

                    VStack(spacing: 14) {
                        if viewModel.mode == .register {
                            IconTextField(
                                placeholder: "Full Name",
                                systemImage: "person.text.rectangle",
                                text: $viewModel.fullName,
                                capitalization: .words,
                                disableAutocorrect: true,
                                contentType: .name
                            )
                        }

                        IconTextField(
                            placeholder: "Email Address",
                            systemImage: "envelope.fill",
                            text: $viewModel.email,
                            keyboard: .emailAddress,
                            capitalization: .never,
                            disableAutocorrect: true,
                            contentType: .emailAddress
                        )

                        IconTextField(
                            placeholder: viewModel.mode == .register
                                ? "Password (min 6 chars, letter + number)"
                                : "Password",
                            systemImage: "lock.fill",
                            text: $viewModel.password,
                            isSecure: true,
                            contentType: viewModel.mode == .login ? .password : .newPassword
                        )

                        if viewModel.mode == .register {
                            IconTextField(
                                placeholder: "Confirm Password",
                                systemImage: "lock.rotation",
                                text: $viewModel.confirmPassword,
                                isSecure: true,
                                contentType: .newPassword
                            )
                        }

                        if let error = viewModel.errorMessage {
                            statusBanner(text: error, isError: true)
                        } else if let info = viewModel.infoMessage {
                            statusBanner(text: info, isError: false)
                        } else if let sessionBanner = sessionManager.statusBannerMessage {
                            statusBanner(text: sessionBanner, isError: true)
                        }

                        Button {
                            Task { await viewModel.submit() }
                        } label: {
                            HStack(spacing: 8) {
                                if viewModel.isSubmitting {
                                    ProgressView().tint(.white)
                                }
                                Text(viewModel.mode == .login ? "Log In" : "Create Account")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(viewModel.isPrimaryActionDisabled)
                        .padding(.top, 4)

                        if viewModel.mode == .login {
                            Button {
                                showingForgotPasswordSheet = true
                            } label: {
                                Text("Forgot Password?")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.blueAccent)
                            }
                            .disabled(viewModel.isSubmitting)
                        } else {
                            Text("New accounts are registered as Independent Users and require email verification.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.top, 2)
                        }

                        authDivider

                        googleSignInButton
                    }
                    .cardStyle()
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(isPresented: $showingForgotPasswordSheet) {
            ForgotPasswordSheet(viewModel: viewModel)
        }
    }

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CraftStockLogoView(badgeSize: 48, showTitle: false)
                Spacer()
                Label("Secure Access", systemImage: "lock.shield.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .liquidGlassCapsule()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Crafto")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(viewModel.mode == .login
                     ? "Sign in with your verified Crafto account"
                     : "Create your personal art & craft inventory workspace")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Theme.blueAccent.opacity(0.24), radius: 18, x: 0, y: 10)
    }

    private var modePicker: some View {
        LiquidGlassContainerView(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(AuthenticationViewModel.Mode.allCases) { item in
                    let isSelected = viewModel.mode == item
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            viewModel.switchMode(to: item)
                        }
                    } label: {
                        modeOptionLabel(item: item, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(5)
            .liquidGlassRoundedRect(cornerRadius: 16)
        }
    }

    @ViewBuilder
    private func modeOptionLabel(item: AuthenticationViewModel.Mode, isSelected: Bool) -> some View {
        let label = Text(item.rawValue)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)

        if #available(iOS 26.0, *) {
            label
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.primaryGradient)
                            .glassEffect(.regular.tint(Theme.blueAccent).interactive(), in: .rect(cornerRadius: 12))
                            .glassEffectID("AuthModePill", in: modeNamespace)
                    }
                }
        } else {
            label
                .background(
                    Group {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.primaryGradient)
                                .matchedGeometryEffect(id: "AuthModePill", in: modeNamespace)
                        }
                    }
                )
        }
    }

    private var firebaseConfigurationBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Firebase Configuration Required")
                    .font(.caption.weight(.bold))
                Text("Add GoogleService-Info.plist to the ArtCraftInventory target to enable Firebase Authentication & Cloud Firestore.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func statusBanner(text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(text)
                .font(.caption.weight(.medium))
            Spacer(minLength: 0)
        }
        .foregroundStyle(isError ? .red : .green)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            (isError ? Color.red : Color.green).opacity(0.09),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private var authDivider: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.secondary.opacity(0.22))
                .frame(height: 1)
            Text("OR")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Rectangle()
                .fill(Color.secondary.opacity(0.22))
                .frame(height: 1)
        }
        .padding(.vertical, 2)
    }

    private var googleSignInButton: some View {
        Button {
            Task { await viewModel.signInWithGoogle() }
        } label: {
            HStack(spacing: 10) {
                GoogleLogoMark()
                Text("Continue with Google")
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .liquidGlassRoundedRect(cornerRadius: 14, interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isSubmitting)
        .opacity(viewModel.isSubmitting ? 0.55 : 1)
    }
}

private struct ForgotPasswordSheet: View {
    @ObservedObject var viewModel: AuthenticationViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var resetEmail: String

    init(viewModel: AuthenticationViewModel) {
        self.viewModel = viewModel
        _resetEmail = State(initialValue: viewModel.email)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Gmail / Email Address", text: $resetEmail)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.emailAddress)
                } header: {
                    Text("Account Email")
                } footer: {
                    Text("Enter your Gmail or account email address. We will send a verification link to your inbox so you can reset or set your password.")
                }

                Section {
                    Button {
                        Task {
                            await viewModel.sendPasswordReset(to: resetEmail)
                            if viewModel.infoMessage != nil {
                                dismiss()
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isSubmitting {
                                ProgressView()
                            }
                            Label("Send Password Reset Email", systemImage: "paperplane.fill")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(viewModel.isSubmitting || resetEmail.trimmed.isEmpty)
                }

                if let error = viewModel.errorMessage {
                    Section {
                        Text(error)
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
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                viewModel.errorMessage = nil
            }
        }
    }
}

private struct GoogleLogoMark: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 24, height: 24)
                .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
            Text("G")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.26, green: 0.52, blue: 0.96),
                            Color(red: 0.92, green: 0.26, blue: 0.21),
                            Color(red: 0.98, green: 0.74, blue: 0.02),
                            Color(red: 0.20, green: 0.66, blue: 0.33)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }
}

#Preview {
    AuthView(sessionManager: SessionManager(startObserving: false))
}
