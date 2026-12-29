import DesignSystem
import SwiftUI

struct Field: View {
    let title: String
    let hint: String
    @Binding var text: String
    let lines: Int

    init(_ title: String, _ hint: String, _ text: Binding<String>, lines: Int = 1) {
        self.title = title
        self.hint = hint
        self._text = text
        self.lines = lines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !title.isEmpty { Text(title).font(.subheadline.bold()) }
            TextField(hint, text: $text, axis: lines == 1 ? .horizontal : .vertical)
                .textFieldStyle(.plain)
                .lineLimit(lines...max(lines, 6))
                .accessibilityLabel(title.isEmpty ? hint : title)
                .padding(15)
                .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct ChipFlow: Layout {
    var gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0,
                      height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, rect) in zip(subviews, arrange(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(rect.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var offset = CGPoint.zero
        var bottom: CGFloat = 0
        return subviews.map { item in
            var size = item.sizeThatFits(.unspecified)
            if size.width > width { size = item.sizeThatFits(.init(width: width, height: nil)) }
            if offset.x > 0 && offset.x + size.width > width { offset = CGPoint(x: 0, y: bottom + gap) }
            let rect = CGRect(origin: offset, size: size)
            offset.x = rect.maxX + gap
            bottom = max(bottom, rect.maxY)
            return rect
        }
    }
}

struct Chip: View {
    let label: String
    var active = true

    var body: some View {
        Text(label).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
            .foregroundStyle(active ? Color.black : .white)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(active ? BuddyStyle.pink : BuddyStyle.surface, in: Capsule())
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct Options: View {
    let title: String
    let choices: [(String, String)]
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.bold())
            ChipFlow {
                ForEach(choices, id: \.0) { code, label in
                    Button { selection = code } label: {
                        Chip(label: label, active: selection == code)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct SectionName: View {
    let title: String

    var body: some View {
        HStack(spacing: 7) {
            Star().fill(BuddyStyle.yellow).frame(width: 19, height: 19)
            Text(title).font(BuddyStyle.title(18))
        }
        .accessibilityAddTraits(.isHeader)
    }
}
