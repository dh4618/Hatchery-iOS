import AuthenticationServices
import GoogleSignInSwift
import SwiftUI
import HatcheryStore

/// Settings' account section: signing in to sync — with Apple, Google, or an email address
/// and a password — and who is signed in.
///
/// Signing in is never required. The app does everything on the phone alone; an account
/// is what keeps it the same on every device, iPhone and Android.
struct AccountSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var askPassword = false
    @State private var deletePassword = ""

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
                EmailSignInForm()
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
                    Button {
                        // An email-only account confirms with its password; the others with
                        // their own sign-in sheet.
                        if Accounts.needsPasswordToDelete(user) { askPassword = true } else { model.deleteAccount() }
                    } label: {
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
            if let notice = model.accountNotice {
                Text(notice)
                    .font(palette.ui(12))
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(model.accountBusy)
        .alert(lang.t("account.delete"), isPresented: $askPassword) {
            SecureField(lang.t("email.passwordPlaceholder"), text: $deletePassword)
            Button(lang.t("account.delete"), role: .destructive) {
                let password = deletePassword
                deletePassword = ""
                if !password.isEmpty { model.deleteAccount(password: password) }
            }
            Button(lang.t("common.cancel"), role: .cancel) { deletePassword = "" }
        } message: {
            Text(lang.t("email.deletePassword"))
        }
    }
}

/// Signing in with an email address and a password, or making an account with them. The
/// buttons are off until what is typed could be sent; the account service has the last
/// word, and its answer shows under the form.
private struct EmailSignInForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.lang) private var lang
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        let toSignIn = EmailSignIn.problem(email: email, password: password, creating: false)
        let toCreate = EmailSignIn.problem(email: email, password: password, creating: true)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Rectangle().fill(palette.line).frame(height: 1)
                SectionLabel(text: lang.t("email.or")).fixedSize()
                Rectangle().fill(palette.line).frame(height: 1)
            }
            .padding(.top, 6)
            TextField(lang.t("email.placeholder"), text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .inputBox()
            SecureField(lang.t("email.passwordPlaceholder"), text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit { if toSignIn == nil { model.signInWithEmail(email, password: password) } }
                .inputBox()
            if toCreate == .shortPassword {
                Hint(text: lang.t("email.tooShort", ["min": String(EmailSignIn.minPassword)]))
            }
            HStack(spacing: 8) {
                Button { model.signInWithEmail(email, password: password) } label: {
                    Text(lang.t("email.signIn")).frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButtonStyle())
                .disabled(toSignIn != nil)
                Button { model.createAccount(email: email, password: password) } label: {
                    Text(lang.t("email.create")).frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle(accentText: true))
                .disabled(toCreate != nil)
            }
            Button(lang.t("email.forgot")) { model.resetPassword(email: email) }
                .font(palette.ui(12, weight: .medium))
                .foregroundStyle(palette.accent)
                .buttonStyle(.plain)
        }
    }
}
