import Foundation

// Signing in with an email address and a password: whether what has been typed is fit to
// send. The account service checks it again and has the last word; this is what lets the
// buttons say so before anything is sent. The same rules as the Android app's EmailSignIn.

public enum EmailSignIn {
    /// The shortest password the account service takes.
    public static let minPassword = 6

    public enum Problem: Hashable, Sendable {
        case notAnEmail, noPassword, shortPassword
    }

    /// As it is sent: without the spaces a keyboard or a paste leaves round it.
    public static func normalized(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One @, something before it, and a domain with a dot inside it — enough to catch a
    /// slip, without turning away an address that is real.
    public static func looksLikeEmail(_ email: String) -> Bool {
        let e = normalized(email)
        if e.contains(where: \.isWhitespace) { return false }
        let parts = e.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        let domain = parts[1]
        guard let dot = domain.firstIndex(of: "."), dot != domain.startIndex else { return false }
        return !domain.hasSuffix(".")
    }

    /// What stops the form being sent, or nil. Signing in only needs a password; making an
    /// account needs one long enough to be accepted.
    public static func problem(email: String, password: String, creating: Bool) -> Problem? {
        if !looksLikeEmail(email) { return .notAnEmail }
        if password.isEmpty { return .noPassword }
        if creating && password.count < minPassword { return .shortPassword }
        return nil
    }
}
