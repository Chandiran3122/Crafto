import SwiftUI

struct EmailVerificationView: View {
    let email: String
    @ObservedObject var sessionManager: SessionManager

    @State private var isWorking = false
    @State private var feedbackMessage: String?
    @State private var isError = false

    var body: some View {
        ZStack {
            GlassBackdropView()

            VStack(spacing: 24) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(Theme.lavenderSurface)
                        .frame(width: 96, height: 96)
                        .liquidGlassCircle()
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(Theme.primaryGradient)
                }

                VStack(spacing: 8) {
                    Text("Verify Your Email")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text("We sent a verification link to:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(email)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.blueAccent)
                    Text("Verify your email address before accessing your Crafto inventory dashboard.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 24)

                if let feedbackMessage {
                    HStack(spacing: 8) {
                        Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        Text(feedbackMessage)
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(isError ? .red : .green)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(
                        (isError ? Color.red : Color.green).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .padding(.horizontal, 24)
                }

                VStack(spacing: 12) {
                    Button {
                        Task { await checkVerification() }
                    } label: {
                        HStack(spacing: 8) {
                            if isWorking {
                                ProgressView().tint(.white)
                            }
                            Text("I've Verified My Email")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isWorking)

                    Button {
                        Task { await resendEmail() }
                    } label: {
                        Text("Resend Verification Email")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .liquidGlassRoundedRect(cornerRadius: 14, interactive: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)

                    Button(role: .destructive) {
                        sessionManager.signOut()
                    } label: {
                        Text("Back to Login")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }

    private func checkVerification() async {
        isWorking = true
        feedbackMessage = nil
        defer { isWorking = false }

        await sessionManager.revalidateSession()
        if case .emailVerificationRequired = sessionManager.authState {
            isError = true
            feedbackMessage = "Your email is not verified yet. Please open the verification link in your inbox."
        }
    }

    private func resendEmail() async {
        isWorking = true
        feedbackMessage = nil
        defer { isWorking = false }

        do {
            try await sessionManager.authService.sendEmailVerification()
            isError = false
            feedbackMessage = "Verification email sent to \(email)."
        } catch {
            isError = true
            feedbackMessage = error.localizedDescription
        }
    }
}

#Preview {
    EmailVerificationView(email: "artist@craftstock.app", sessionManager: .preview())
}
