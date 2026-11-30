import SwiftUI
import HatcheryStore

// The icons a goal can wear. The id is what is stored on the goal, so these strings are
// permanent — renaming one would take its icon off every goal that has it. The name a
// person sees is in the strings, as goalIcon.<id>.

struct GoalIcon: Identifiable, Sendable {
    let id: String
    let symbol: String
}

enum GoalIcons {
    static let all: [GoalIcon] = [
        GoalIcon(id: "dumbbell", symbol: "dumbbell"),
        GoalIcon(id: "book", symbol: "book"),
        GoalIcon(id: "heart", symbol: "heart"),
        GoalIcon(id: "sparkles", symbol: "sparkles"),
        GoalIcon(id: "coffee", symbol: "cup.and.saucer"),
        GoalIcon(id: "music", symbol: "music.note"),
        GoalIcon(id: "leaf", symbol: "leaf"),
        GoalIcon(id: "code", symbol: "chevron.left.forwardslash.chevron.right"),
        GoalIcon(id: "wallet", symbol: "creditcard"),
        GoalIcon(id: "bed", symbol: "bed.double"),
        GoalIcon(id: "bike", symbol: "bicycle"),
        GoalIcon(id: "camera", symbol: "camera"),
        GoalIcon(id: "paw", symbol: "pawprint"),
        GoalIcon(id: "food", symbol: "fork.knife"),
        GoalIcon(id: "brain", symbol: "brain"),
        GoalIcon(id: "sun", symbol: "sun.max"),
    ]

    /// The symbol for a stored icon id; nil for none, or for one this version does not
    /// know, so the goal keeps its plain dot.
    static func symbol(_ id: String?) -> String? {
        guard let id else { return nil }
        return all.first { $0.id == id }?.symbol
    }
}

/// A goal's mark: its icon if it has one, else a dot in its colour.
struct GoalMark: View {
    let icon: String?
    let color: Color
    var size: CGFloat = 13
    var dot: CGFloat = 8

    var body: some View {
        if let symbol = GoalIcons.symbol(icon) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        } else {
            Circle().fill(color).frame(width: dot, height: dot)
        }
    }
}
