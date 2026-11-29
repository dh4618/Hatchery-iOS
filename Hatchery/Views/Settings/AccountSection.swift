import AuthenticationServices
import GoogleSignInSwift
import SwiftUI
import HatcheryStore

/// Settings' account section: signing in to sync, and who is signed in.
///
/// Signing in is never required. The app does everything on the phone alone; an account
/// is what keeps it the same on every device, iPhone and Android.
struct AccountSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch model.account {
            case .unavailable:
                Hint(text: lang.t("account.unavailable"))
            case .signedOut:
                Hint(text: lang.t("account.syncHint"))
                SignInWithAppleButton(.signIn) { request in
                    model.prepareApple(request)
                } onCompletion: { result in
                    model.finishApple(result)
                }
                .signInWithAppleButtonStyle(palette.isDark ? .white : .black)
                .frame(height: 44)
                // The style is read once, when the button is made, so a theme change makes a
                // new one.
                .id(palette.isDark)
                if model.accounts?.googleReady == true {
                    GoogleSignInButton(scheme: palette.isDark ? .dark : .light, style: .wide) {
                        model.signInWithGoogle()
                    }
                }
            case .signedIn(let user):
                Text(user.name.isEmpty ? lang.t("account.signedIn") : lang.t("account.signedInAs", ["name": user.name]))
                    .font(palette.ui(14, weight: .medium))
                    .foregroundStyle(palette.ink)
                if model.joining { Hint(text: lang.t("account.joining")) }
                HStack(spacing: 8) {
                    Button { model.signOut() } label: {
                        Label(lang.t("account.signOut"), systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QuietButtonStyle())
                    Button { model.deleteAccount() } label: {
                        Label(lang.t("account.delete"), systemImage: "trash").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QuietButtonStyle(danger: true))
                }
            }
            if model.accountBusy {
                HStack(spacing: 8) {
                    ProgressView()
                    Hint(text: lang.t("account.working"))
                }
            }
            if let problem = model.accountError {
                Text(problem)
                    .font(palette.ui(12))
                    .foregroundStyle(palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(model.accountBusy)
    }
}
