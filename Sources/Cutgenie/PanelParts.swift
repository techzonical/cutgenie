import SwiftUI

// The 26.2 panel layout shared by Effects, Color and Audio: plain-word sliders and "Start from" buttons on top,
// then Advanced: a row of cards, the chosen card's full controls under it (the existing sections, one at a time).

private struct FocusKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    /// when set, only the InspectorSection with this title is shown (and always open)
    var sectionFocus: String? { get { self[FocusKey.self] } set { self[FocusKey.self] = newValue } }
}

/// a plain-word slider: name, slider, value. One undo step per drag.
struct QuickSlider: View {
    let title: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let text: (Double) -> String
    var help: String = ""
    var neutral: Double? = nil
    let commit: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12)).frame(width: 86, alignment: .leading)
            Slider(value: Binding(get: { min(range.upperBound, max(range.lowerBound, value.wrappedValue)) }, set: { value.wrappedValue = $0 }),
                   in: range, onEditingChanged: { if !$0 { commit() } }).controlSize(.small)
            Button(text(value.wrappedValue)) { if let n = neutral { value.wrappedValue = n; commit() } }
                .buttonStyle(.plain).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                .help(neutral == nil ? "" : "Click to reset")
        }.help(help)
    }
}

/// "Start from" buttons that wrap onto more lines
struct ChipRow: View {
    let items: [(String, Bool, () -> Void)]
    var body: some View {
        FlowLayout(spacing: 5) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                Button { it.2() } label: {
                    Text(it.0).font(.system(size: 11)).padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(it.1 ? Brand.accent.opacity(0.25) : Color.white.opacity(0.06)))
                        .overlay(Capsule().stroke(it.1 ? Brand.accent : Color.white.opacity(0.12)))
                        .foregroundStyle(it.1 ? Brand.accent : Color.primary)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 300; var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews { let z = s.sizeThatFits(.unspecified); if x + z.width > w, x > 0 { x = 0; y += row + spacing; row = 0 }; x += z.width + spacing; row = max(row, z.height) }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, row: CGFloat = 0
        for s in subviews { let z = s.sizeThatFits(.unspecified); if x + z.width > b.maxX, x > b.minX { x = b.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified); x += z.width + spacing; row = max(row, z.height) }
    }
}

/// a small heading inside the simple part
struct QuickHeading: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 4) }
}

/// Advanced: a row of cards (icon + name, a dot when changed); the chosen card's section shows under it
struct AdvancedCards<Content: View>: View {
    let cards: [(String, Bool)]          // section title, changed
    @AppStorage private var open: Bool
    @AppStorage private var chosen: String
    @Environment(\.sectionFilter) private var filter
    @ViewBuilder let content: () -> Content
    init(key: String, cards: [(String, Bool)], @ViewBuilder content: @escaping () -> Content) {
        self.cards = cards; self.content = content
        _open = AppStorage(wrappedValue: false, "panel.advanced." + key)
        _chosen = AppStorage(wrappedValue: cards.first?.0 ?? "", "panel.card." + key)
    }
    var searching: Bool { !filter.trimmingCharacters(in: .whitespaces).isEmpty }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeInOut(duration: 0.18)) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open || searching ? 90 : 0))
                    Text("Advanced").font(.system(size: 12, weight: .semibold))
                    let n = cards.filter(\.1).count
                    if n > 0 { Text("\(n) changed").font(.caption2).foregroundStyle(Brand.accent) }
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(.secondary)
            if open || searching {
                if !searching {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 4)], spacing: 4) {
                        ForEach(cards, id: \.0) { c in
                            let on = (cards.contains { $0.0 == chosen } ? chosen : cards.first?.0) == c.0
                            Button { chosen = c.0 } label: {
                                VStack(spacing: 2) {
                                    ZStack(alignment: .topTrailing) {
                                        Image(systemName: SectionIcon.symbol(c.0)).font(.system(size: 13)).frame(width: 22, height: 18)
                                        if c.1 { Circle().fill(Brand.accent).frame(width: 5, height: 5).offset(x: 3, y: -1) }
                                    }
                                    Text(c.0).font(.system(size: 9.5)).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Brand.accent.opacity(0.2) : Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? Brand.accent : Color.white.opacity(0.08)))
                                .foregroundStyle(on ? Brand.accent : (c.1 ? Color.primary : Color.secondary))
                            }.buttonStyle(.plain).help(c.0)
                        }
                    }
                }
                content().environment(\.sectionFocus, searching ? nil : (cards.contains { $0.0 == chosen } ? chosen : cards.first?.0))
            }
        }
    }
}

/// the simple part's box
struct QuickBox<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) { content() }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.07)))
    }
}
