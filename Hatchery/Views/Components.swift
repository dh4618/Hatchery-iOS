import SwiftUI
import HatcheryStore

// The small pieces every screen is built from, styled after the prototype's.

/// "TIMED", "REPEATED": small capitals over a group.
struct SectionLabel: View {
    let text: String
    var size: CGFloat = 11
    /// "From earlier" is in the accent; everything else in the muted colour.
    var color: Color?
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text.uppercased())
            .font(palette.ui(size, weight: .semibold))
            .tracking(size * 0.1)
            .foregroundStyle(color ?? palette.muted)
    }
}

/// The label over a field in a form.
struct FieldLabel: View {
    let text: String
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text.uppercased())
            .font(palette.ui(12, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Hint: View {
    let text: String
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text)
            .font(palette.ui(12))
            .foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Something with nothing in it yet.
struct EmptyNote: View {
    let text: String
    var padding: CGFloat = 10
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text)
            .font(palette.ui(13))
            .foregroundStyle(palette.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, padding)
    }
}

struct TimeBadge: View {
    let time: String
    @Environment(\.palette) private var palette

    var body: some View {
        Text(time)
            .font(palette.mono(11))
            .foregroundStyle(palette.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(palette.mutedSoft, in: RoundedRectangle(cornerRadius: 4))
    }
}

/// A price: the small drawn star and a number.
struct StarPrice: View {
    let amount: Int
    var tint: UInt32?

    var body: some View {
        HStack(spacing: 5) {
            PixelView(sprite: Sprites.starSmall, size: 14, tint: tint)
            Text("\(amount)")
        }
    }
}

/// Two or more choices side by side, one of them on.
struct Segmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                let on = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(palette.ui(13, weight: .medium))
                        .foregroundStyle(on ? palette.surface : palette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(on ? palette.accent : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if i < options.count - 1 {
                    Rectangle().fill(palette.line).frame(width: 1)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
    }
}

/// The quiet bordered button: "Every day", "Add goal", "Open".
struct QuietButtonStyle: ButtonStyle {
    var danger = false
    var accentText = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(palette.ui(12, weight: .medium))
            .foregroundStyle(danger ? palette.danger : accentText ? palette.accent : palette.muted)
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .background(palette.bg, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(configuration.isPressed ? palette.muted : palette.line, lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.6)
    }
}

/// Filled in the accent: Save, Buy, Feed.
struct FilledButtonStyle: ButtonStyle {
    var size: CGFloat = 13
    /// A game button — a price, Feed, Collect — in the pixel face.
    var pixel = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(pixel ? palette.pixel(size, weight: .semibold) : palette.ui(size, weight: .semibold))
            .foregroundStyle(palette.onAccent)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(palette.accent, in: RoundedRectangle(cornerRadius: 8))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
    }
}

/// A pill: a goal filter, a goal choice in the form.
struct PillButtonStyle: ButtonStyle {
    var on: Bool
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(palette.ui(13, weight: .medium))
            .foregroundStyle(on ? palette.bg : palette.ink)
            .lineLimit(1)
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(on ? palette.ink : palette.surface, in: Capsule())
            .overlay(Capsule().stroke(on ? palette.ink : palette.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// A plain icon button in the muted colour.
struct IconButton: View {
    let symbol: String
    var size: CGFloat = 15
    var danger = false
    var label: String?
    let action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(danger ? palette.danger : palette.muted)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? symbol)
    }
}

struct CardBackground: ViewModifier {
    var radius: CGFloat = 12
    var padding: CGFloat = 14
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(palette.line, lineWidth: 1))
    }
}

/// A sprite's frame: a 2pt line on each side and none at the corners, so each corner is a
/// missing pixel — the outline every pet is drawn with. Drawn just outside the view, as the
/// web draws it, so nothing inside moves when a card is chosen and its frame changes colour.
struct PixelFrame: Shape {
    var width: CGFloat = 2

    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = width
        p.addRect(CGRect(x: r.minX + w, y: r.minY, width: r.width - 2 * w, height: w))
        p.addRect(CGRect(x: r.minX + w, y: r.maxY - w, width: r.width - 2 * w, height: w))
        p.addRect(CGRect(x: r.minX, y: r.minY + w, width: w, height: r.height - 2 * w))
        p.addRect(CGRect(x: r.maxX - w, y: r.minY + w, width: w, height: r.height - 2 * w))
        return p
    }
}

/// The game's cards — the collection, the Feeding card, the album, store rows, the quest —
/// framed like a sprite, square, in the accent colour when chosen. Task lists and settings
/// keep `card()`.
struct PixelCard: ViewModifier {
    var on = false
    var padding: CGFloat?
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .padding(padding ?? 0)
            .background(palette.surface)
            .overlay(PixelFrame().fill(on ? palette.accent : palette.line).padding(-2))
            .padding(2)
    }
}

extension View {
    func card(radius: CGFloat = 12, padding: CGFloat = 14) -> some View {
        modifier(CardBackground(radius: radius, padding: padding))
    }

    func pixelCard(on: Bool = false, padding: CGFloat? = nil) -> some View {
        modifier(PixelCard(on: on, padding: padding))
    }

    /// A hairline under a row.
    func hairline() -> some View {
        modifier(Hairline())
    }
}

private struct Hairline: ViewModifier {
    @Environment(\.palette) private var palette
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { Rectangle().fill(palette.line).frame(height: 1) }
    }
}

/// Lays its children out in rows, wrapping when a row is full — goal pickers, the dots
/// of a report, the meta line under a task.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * (lineSpacing ?? spacing)
        // As wide as its widest row: a wrapping row is as wide as it needs to be, not as
        // wide as it is offered, so it sits in a stack like any other view.
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + (lineSpacing ?? spacing)
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

/// A date in a form, written as the app writes dates (Preferences → Date format) rather than
/// in the phone's own format; tapping it opens a calendar.
struct DayField: View {
    @Binding var date: Date
    var from: Date?
    @Environment(\.lang) private var lang
    @Environment(\.palette) private var palette
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Text(lang.fullDate(LocalDay.key(date)))
                .font(palette.ui(15, weight: .medium))
                .foregroundStyle(open ? palette.accent : palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(palette.mutedSoft, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open) {
            Group {
                if let from {
                    DatePicker("", selection: $date, in: from..., displayedComponents: .date)
                } else {
                    DatePicker("", selection: $date, displayedComponents: .date)
                }
            }
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(palette.accent)
            .frame(width: 320)
            .padding(8)
            .presentationCompactAdaptation(.popover)
        }
    }
}
