import Testing
@testable import HatcheryCore

// The same cases as the Android app's EmailSignInTests.

@Suite("Signing in with an email address")
struct EmailSignInTests {
    @Test func anAddressIsCheckedForSlipsNotForPerfection() {
        for ok in ["a@b.co", "  danni@example.com ", "first.last+tag@mail.example.org", "x@sub.domain.uk"] {
            #expect(EmailSignIn.looksLikeEmail(ok), "\(ok)")
        }
        for bad in ["", "   ", "example.com", "@example.com", "a@", "a@b", "a@.com", "a@b.", "a@@b.com", "a b@c.com", "a@b@c.com"] {
            #expect(!EmailSignIn.looksLikeEmail(bad), "\(bad)")
        }
        #expect(EmailSignIn.normalized("  danni@example.com\n") == "danni@example.com")
    }

    @Test func signingInNeedsAPasswordAndMakingAnAccountNeedsALongEnoughOne() {
        #expect(EmailSignIn.problem(email: "nope", password: "secret1", creating: false) == .notAnEmail)
        #expect(EmailSignIn.problem(email: "a@b.co", password: "", creating: false) == .noPassword)
        #expect(EmailSignIn.problem(email: "a@b.co", password: "abc", creating: false) == nil, "an old short password still signs in")
        #expect(EmailSignIn.problem(email: "a@b.co", password: "abc", creating: true) == .shortPassword)
        #expect(EmailSignIn.problem(email: "a@b.co", password: String(repeating: "a", count: EmailSignIn.minPassword), creating: true) == nil)
    }
}
