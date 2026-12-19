import SwiftUI

struct AccountDisabledView: View {
    let email: String
    @ObservedObject var sessionManager: SessionManager

    var body: some View {
        ZStack {
            GlassBackdropView()

            VStack(spacing: 22) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(Color.red.opacity(0.12))
                        .frame(width: 96, height: 96)
                        .liquidGlassCircle(tint: .red)
                    Image(systemName: "person.crop.circle.badge.exclamationmark")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(.red)
                }

                VStack(spacing: 8) {
                    Text("Account Deactivated")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text(email)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Your account has been deactivated by an administrator. Access to protected inventory features is disabled.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 28)

                Button {
                    sessionManager.signOut()
                } label: {
                    Text("Return to Login")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 28)

                Spacer()
            }
        }
    }
}

#Preview {
    AccountDisabledView(email: "disabled@craftstock.app", sessionManager: .preview())
}
