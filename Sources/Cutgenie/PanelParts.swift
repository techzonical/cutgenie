import SwiftUI

// The 26.2 panel layout shared by Effects, Color and Audio: plain-word sliders and "Start from" buttons on top,
// then Advanced: a row of cards, the chosen card's full controls under it (the existing sections, one at a time).

private struct FocusKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    /// when set, only the InspectorSection with this title is shown (and always open)
    var sectionFocus: String? { get { self[FocusKey.self] } set { self[FocusKey.self] = newValue } }
}

/// a plain-word slider: name, a track (a colour gradient that shows what it does, or grey with the amount filled in),
/// and the value. One undo step per drag; double-click the track or click the value to reset.
struct QuickSlider: View {
    let title: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let text: (Double) -> String
    var help: String = ""
    var neutral: Double? = nil
    var gradient: [Color]? = nil
    let commit: () -> Void
    @State private var dragging = false
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12)).frame(width: 84, alignment: .leading)
            GeometryReader { g in
                let w = g.size.width, span = range.upperBound - range.lowerBound
                let f = { (v: Double) in CGFloat((min(range.upperBound, max(range.lowerBound, v)) - range.lowerBound) / span) * w }
                let x = f(value.wrappedValue), x0 = f(neutral ?? range.lowerBound)
                ZStack(alignment: .leading) {
                    if let gr = gradient {
                        Capsule().fill(LinearGradient(colors: gr, startPoint: .leading, endPoint: .trailing)).frame(height: 6)
                    } else {
                        Capsule().fill(Color.white.opacity(0.12)).frame(height: 4)
                        Rectangle().fill(Brand.accent).frame(width: abs(x - x0), height: 4).offset(x: min(x, x0))
                    }
                    Circle().fill(Color.white).frame(width: 13, height: 13).shadow(color: .black.opacity(0.4), radius: 1.5, y: 0.5)
                        .scaleEffect(dragging ? 1.15 : 1).offset(x: x - 6.5)
                }
                .frame(height: g.size.height).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    dragging = true
                    value.wrappedValue = range.lowerBound + Double(min(max(v.location.x / max(w, 1), 0), 1)) * span
                }.onEnded { _ in dragging = false; commit() })
                .onTapGesture(count: 2) { if let n = neutral { value.wrappedValue = n; commit() } }
            }.frame(height: 18)
            Button(text(value.wrappedValue)) { if let n = neutral { value.wrappedValue = n; commit() } }
                .buttonStyle(.plain).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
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

/// Quick / Full controls switch at the top of a panel. Full controls: a column of section icons on the left (a dot when
/// that section is changed), the chosen section on the right. A search in the panel shows every matching section.
struct PanelModes<Quick: View, Full: View>: View {
    let cards: [(String, Bool)]          // section title, changed
    @AppStorage private var full: Bool
    @AppStorage private var chosen: String
    @Environment(\.sectionFilter) private var filter
    @ViewBuilder let quick: () -> Quick
    @ViewBuilder let fullContent: () -> Full
    init(key: String, cards: [(String, Bool)], @ViewBuilder quick: @escaping () -> Quick, @ViewBuilder full: @escaping () -> Full) {
        self.cards = cards; self.quick = quick; self.fullContent = full
        _full = AppStorage(wrappedValue: false, "panel.full." + key)
        _chosen = AppStorage(wrappedValue: cards.first?.0 ?? "", "panel.card." + key)
    }
    var searching: Bool { !filter.trimmingCharacters(in: .whitespaces).isEmpty }
    var current: String? { cards.contains { $0.0 == chosen } ? chosen : cards.first?.0 }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let n = cards.filter(\.1).count
            Picker("", selection: $full) {
                Text("Quick").tag(false)
                Text(n > 0 ? "Full controls · \(n) changed" : "Full controls").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            if searching {
                fullContent()
            } else if !full {
                quick()
            } else {
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 4) {
                        ForEach(cards, id: \.0) { c in
                            let on = current == c.0
                            Button { chosen = c.0 } label: {
                                Image(systemName: SectionIcon.symbol(c.0)).font(.system(size: 14))
                                    .frame(width: 32, height: 30)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(on ? Brand.accent.opacity(0.22) : Color.white.opacity(0.05)))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? Brand.accent : Color.clear, lineWidth: 1.5))
                                    .overlay(alignment: .topTrailing) { if c.1 { Circle().fill(Brand.accent).frame(width: 6, height: 6).offset(x: -3, y: 3) } }
                                    .foregroundStyle(on ? Brand.accent : (c.1 ? Color.primary : Color.secondary))
                            }.buttonStyle(.plain).help(c.0)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) { fullContent() }
                        .environment(\.sectionFocus, current)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// a tile in a grid: icon (or a picture), name; lit when on
struct Tile: View {
    let title: String
    var icon: String? = nil
    var picture: CGImage? = nil
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            if picture != nil || icon == nil {
                ZStack(alignment: .bottomLeading) {
                    if let p = picture { Image(decorative: p, scale: 1).resizable().aspectRatio(contentMode: .fill) } else { Color.white.opacity(0.06) }
                    Text(title).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 38).clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? Brand.accent : Color.white.opacity(0.1), lineWidth: on ? 1.5 : 0.5))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: icon!).font(.system(size: 12)).frame(width: 16)
                    Text(title).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    if on { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                }
                .padding(.horizontal, 8).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(on ? Brand.accent.opacity(0.2) : Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? Brand.accent : Color.white.opacity(0.08), lineWidth: on ? 1.5 : 0.5))
                .foregroundStyle(on ? Brand.accent : Color.primary)
            }
        }.buttonStyle(.plain).contentShape(Rectangle())
    }
}

/// one thin line naming what the panel works on, with an optional control on the right
struct TargetStrip<Trailing: View>: View {
    let icon: String
    let text: String
    @ViewBuilder let trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(text).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            trailing()
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.05)))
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
