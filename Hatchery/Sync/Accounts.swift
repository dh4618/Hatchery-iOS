import AuthenticationServices
import CryptoKit
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation
@preconcurrency import GoogleSignIn
import UIKit

/// Who is signed in, as plain values the rest of the app can hold.
struct AccountUser: Equatable, Sendable {
    var uid: String
    /// What to call the account on screen: its email, else its name.
    var name: String
    /// "apple.com", "google.com".
    var providers: [String]
}

enum AccountError: LocalizedError {
    case googleNotSetUp
    case noToken

    var errorDescription: String? {
        switch self {
        case .googleNotSetUp: "Google sign-in isn't set up in this build."
        case .noToken: "The sign-in didn't come back with what it needed."
        }
    }
}

/// Signing in, out, and deleting the account — Firebase Auth, with Apple, Google, and an
/// email address and password as the ways in. Nothing here holds the person's password: Apple and Google check who
/// they are, and Firebase only ever sees a token saying so.
///
/// The app only has accounts when it was built with its Firebase settings file,
/// `GoogleService-Info.plist`. Without one, `start()` returns nil and the app is the same
/// app, keeping everything on the phone.
@MainActor
final class Accounts {
    private var handle: AuthStateDidChangeListenerHandle?
    /// The one-time code sent with a Sign in with Apple request, which Firebase checks the
    /// answer against so an answer meant for something else can't be replayed here.
    private var nonce: String?

    static func start() -> Accounts? {
        if FirebaseApp.app() == nil {
            guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return nil }
            FirebaseApp.configure()
            // Keep the whole account on the phone, never trimmed to make room: the app reads
            // it from there and asks the server only for what changed (see CloudStore).
            let db = Firestore.firestore()
            let settings = db.settings
            settings.cacheSettings = PersistentCacheSettings(sizeBytes: NSNumber(value: FirestoreCacheSizeUnlimited))
            db.settings = settings
        }
        return Accounts()
    }

    /// Hears who is signed in now, and every change after: signing in, signing out, a
    /// relaunch restoring the session.
    func listen(_ changed: @escaping @MainActor (AccountUser?) -> Void) {
        handle = Auth.auth().addStateDidChangeListener { _, user in
            let value = user.map(Accounts.describe)
            MainActor.assumeIsolated { changed(value) }
        }
    }

    nonisolated static func describe(_ user: User) -> AccountUser {
        let name = user.email ?? user.providerData.compactMap { $0.email }.first ?? user.displayName ?? ""
        return AccountUser(uid: user.uid, name: name, providers: user.providerData.map { $0.providerID })
    }

    // ---- Apple ----

    /// Fills in the request the Sign in with Apple button makes.
    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let raw = Self.randomNonce()
        nonce = raw
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(raw)
    }

    /// What the Sign in with Apple button answered, turned into a Firebase sign-in.
    func signInWithApple(idToken: String?, fullName: PersonNameComponents?) async throws {
        guard let idToken, let nonce else { throw AccountError.noToken }
        try await signIn(OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: nonce, fullName: fullName))
    }

    // ---- Google ----

    /// Google sign-in needs two things from the build: Firebase's client id, and the URL
    /// Google calls back on registered in the app's Info.plist (see the README). Without
    /// the second, Google's SDK stops the app rather than failing, so the button is not
    /// shown until both are there.
    var googleReady: Bool {
        guard let id = FirebaseApp.app()?.options.clientID else { return false }
        return Self.urlSchemes.contains(Self.reversed(id))
    }

    func signInWithGoogle() async throws {
        let tokens = try await googleTokens()
        try await signIn(GoogleAuthProvider.credential(withIDToken: tokens.id, accessToken: tokens.access))
    }

    static func handle(_ url: URL) -> Bool { GIDSignIn.sharedInstance.handle(url) }

    private struct GoogleTokens: Sendable {
        var id: String
        var access: String
    }

    private func googleTokens() async throws -> GoogleTokens {
        guard googleReady, let clientID = FirebaseApp.app()?.options.clientID, let presenter = Self.presenter() else {
            throw AccountError.googleNotSetUp
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        return try await withCheckedThrowingContinuation { (done: CheckedContinuation<GoogleTokens, Error>) in
            GIDSignIn.sharedInstance.signIn(withPresenting: presenter) { result, error in
                if let error {
                    done.resume(throwing: error)
                } else if let user = result?.user, let id = user.idToken?.tokenString {
                    done.resume(returning: GoogleTokens(id: id, access: user.accessToken.tokenString))
                } else {
                    done.resume(throwing: AccountError.noToken)
                }
            }
        }
    }

    // ---- email and password ----

    func signInWithEmail(_ email: String, password: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Auth.auth().signIn(withEmail: email, password: password) { _, error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    /// A new account, signed in to at once. Firebase then emails a link to confirm the
    /// address is theirs: an address nobody has confirmed can be taken over by a Google
    /// sign-in for it, so the link is worth sending, but not worth failing the sign-up over.
    func createAccount(email: String, password: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Auth.auth().createUser(withEmail: email, password: password) { _, error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
        Auth.auth().currentUser?.sendEmailVerification { _ in }
    }

    /// Firebase emails a link to a page of its own where a new password is chosen.
    func sendPasswordReset(_ email: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Auth.auth().sendPasswordReset(withEmail: email) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    // ---- out, and gone ----

    func signOut() throws {
        GIDSignIn.sharedInstance.signOut()
        try Auth.auth().signOut()
    }

    /// Deletes the account and everything in it. The person signs in once more first: an
    /// account can only be deleted soon after signing in, and Apple asks that an app
    /// revoke its Sign in with Apple when the account goes. An account with only an email
    /// and a password does that with `password`, which the screen asks for. `deleteData`
    /// runs in between, while the account can still reach its own records.
    ///
    /// Revoking is the one step that does not stop the rest: Firebase can only do it with
    /// the project's Sign in with Apple key (see the README), and a deletion that stopped
    /// there would leave an account with nothing in it. So the account goes regardless,
    /// and this returns true when Sign in with Apple is still connected, for the person to
    /// be told where to remove it themselves.
    @discardableResult
    func deleteAccount(password: String? = nil, deleteData: () async throws -> Void) async throws -> Bool {
        guard let providers = Auth.auth().currentUser?.providerData.map({ $0.providerID }) else { return false }
        var appleCode: String?
        if providers.contains("apple.com") {
            let raw = Self.randomNonce()
            let answer = try await AppleAuthorizer().request(hashedNonce: Self.sha256(raw))
            guard let token = answer.idToken else { throw AccountError.noToken }
            try await reauthenticate(OAuthProvider.appleCredential(withIDToken: token, rawNonce: raw, fullName: nil))
            appleCode = answer.code
        } else if providers.contains("google.com") {
            let tokens = try await googleTokens()
            try await reauthenticate(GoogleAuthProvider.credential(withIDToken: tokens.id, accessToken: tokens.access))
        } else if providers.contains("password"), let password, let email = Auth.auth().currentUser?.email {
            try await reauthenticate(EmailAuthProvider.credential(withEmail: email, password: password))
        }
        try await deleteData()
        var appleStillConnected = false
        if let appleCode {
            do {
                try await revokeApple(appleCode)
            } catch {
                appleStillConnected = true
                #if DEBUG
                print("Sign in with Apple was not revoked, so the account is deleted without it: \(error)")
                #endif
            }
        }
        try await deleteUser()
        GIDSignIn.sharedInstance.signOut()
        return appleStillConnected
    }

    // ---- Firebase, one call at a time ----

    private func signIn(_ credential: AuthCredential) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Auth.auth().signIn(with: credential) { _, error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    private func reauthenticate(_ credential: AuthCredential) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            guard let user = Auth.auth().currentUser else { done.resume(); return }
            user.reauthenticate(with: credential) { _, error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    private func revokeApple(_ code: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            Auth.auth().revokeToken(withAuthorizationCode: code) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    private func deleteUser() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            guard let user = Auth.auth().currentUser else { done.resume(); return }
            user.delete { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    /// What went wrong with an email sign-in, as the key of the words for it; nil for
    /// anything else, which is reported as it comes. Firebase's error codes are fixed
    /// numbers in its error domain, the same on every version of the SDK.
    nonisolated static func emailProblemKey(_ error: Error) -> String? {
        let ns = error as NSError
        guard ns.domain == "FIRAuthErrorDomain" else { return nil }
        switch ns.code {
        case 17004, 17009, 17011: return "email.badCredentials" // invalid credential, wrong password, no such user
        case 17007: return "email.inUse"
        case 17008: return "email.invalid"
        case 17026: return "email.tooShort" // weak password
        case 17010: return "email.tooManyTries"
        case 17020: return "email.network"
        default: return nil
        }
    }

    /// Only an email and a password: deleting the account asks for the password, as there
    /// is no Apple or Google sheet to confirm who it is.
    nonisolated static func needsPasswordToDelete(_ user: AccountUser) -> Bool {
        user.providers.contains("password") && !user.providers.contains("google.com") && !user.providers.contains("apple.com")
    }

    /// The person closed the sign-in sheet: not something to report as a failure.
    nonisolated static func isCancellation(_ error: Error) -> Bool {
        if let apple = error as? ASAuthorizationError, apple.code == .canceled { return true }
        let ns = error as NSError
        return ns.domain == "com.google.GIDSignIn" && ns.code == -5
    }

    // ---- plumbing ----

    nonisolated static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in charset.randomElement(using: &generator)! })
    }

    nonisolated static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc", the
    /// scheme Google calls back on.
    nonisolated static func reversed(_ clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    static var urlSchemes: [String] {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    }

    static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
    }

    static func presenter() -> UIViewController? {
        var top = keyWindow()?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Sign in with Apple, asked for from code rather than from its button — to confirm who
/// it is before the account is deleted.
@MainActor
private final class AppleAuthorizer: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    struct Answer: Sendable {
        var idToken: String?
        var code: String?
    }

    private var continuation: CheckedContinuation<Answer, Error>?
    /// The controller holds its delegate weakly; this keeps the delegate until it answers.
    private var keepAlive: AppleAuthorizer?

    func request(hashedNonce: String) async throws -> Answer {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.nonce = hashedNonce
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        return try await withCheckedThrowingContinuation { (done: CheckedContinuation<Answer, Error>) in
            continuation = done
            keepAlive = self
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let apple = authorization.credential as? ASAuthorizationAppleIDCredential
        let answer = Answer(idToken: apple?.identityToken.flatMap { String(data: $0, encoding: .utf8) },
                            code: apple?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) })
        MainActor.assumeIsolated { self.finish(.success(answer)) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated { self.finish(.failure(error)) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { Accounts.keyWindow() ?? UIWindow() }
    }

    private func finish(_ result: Result<Answer, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        keepAlive = nil
    }
}
