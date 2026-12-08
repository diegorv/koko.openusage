import AppKit

/// Each account has one mark. Read down each pair, then across to the next column.
/// An unpaired last reading gets the larger type. Two neighboring accounts with one reading each share a
/// column, each line led by its own small mark. A segmented gauge follows each value that has a limit.
@MainActor
enum MenuBarStripLayout {
    typealias Item = MenuBarContent.Item
    static let markSize: CGFloat = 16
    static let markGap: CGFloat = 4
    static let lineMarkSize: CGFloat = 9
    static let lineGap: CGFloat = 3
    static let segmentCount = 5
    static let segmentWidth: CGFloat = 4
    static let segmentSpacing: CGFloat = 1
    static var gaugeWidth: CGFloat { CGFloat(segmentCount) * segmentWidth + CGFloat(segmentCount - 1) * segmentSpacing }

    struct Column: Identifiable {
        let items: [Item]
        let mark: Provider?
        /// A mark per line, for two accounts sharing the column.
        let lineMarks: [Provider]?
        let gap: CGFloat
        let font: NSFont
        let valueWidth: CGFloat
        let hasGauges: Bool

        /// Everything right of the column's mark: line marks, values and gauges.
        @MainActor var width: CGFloat {
            (lineMarks == nil ? 0 : lineMarkSize + lineGap) + valueWidth + (hasGauges ? lineGap + gaugeWidth : 0)
        }

        var id: String { items[0].id }

        @MainActor var totalWidth: CGFloat {
            guard let mark else { return gap + width }
            let badge = AccountBadge.overhang(for: mark.badge).width
            return gap + markSize + badge + markGap + width
        }
    }

    /// A status item grows left from its right edge. Allow for the button's side margins
    /// and a small gap before the notch.
    static func availableWidth(rightEdge: CGFloat, screen: CGRect, rightOfNotch: CGRect?) -> CGFloat {
        let area = rightOfNotch ?? screen
        return max(0, min(rightEdge, area.maxX) - area.minX - 24)
    }

    private static func column(_ items: [Item], mark: Provider?, lineMarks: [Provider]? = nil, gap: CGFloat) -> Column {
        let font: NSFont = items.count == 1
            ? .monospacedDigitSystemFont(ofSize: 12, weight: .bold)
            : .monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        let width = items.reduce(CGFloat.zero) { width, item in
            return max(width, ceil((item.value as NSString).size(withAttributes: [.font: font]).width))
        }
        return Column(
            items: items, mark: mark, lineMarks: lineMarks, gap: gap, font: font, valueWidth: width,
            hasGauges: items.contains { $0.fraction != nil }
        )
    }

    static func columns(for content: MenuBarContent) -> [Column] {
        let items = content.items
        let width = content.availableWidth
        var columns: [Column] = []
        var used: CGFloat = content.updateAvailable ? markSize : 0
        var index = 0
        func isAlone(_ i: Int) -> Bool {
            i < items.count && items[i].provider.badge == nil
                && (i == 0 || items[i - 1].provider.id != items[i].provider.id)
                && (i + 1 == items.count || items[i + 1].provider.id != items[i].provider.id)
        }
        while index < items.count {
            let first = items[index]
            if isAlone(index), isAlone(index + 1) {
                let gap: CGFloat = used == 0 ? 0 : 11
                let shared = column([first, items[index + 1]], mark: nil, lineMarks: [first.provider, items[index + 1].provider], gap: gap)
                if used + shared.totalWidth <= width {
                    columns.append(shared)
                    used += shared.totalWidth
                    index += 2
                    continue
                }
            }
            let sameAccount = index > 0 && items[index - 1].provider.id == first.provider.id
            let mark = sameAccount ? nil : first.provider
            let gap: CGFloat = used == 0 ? 0 : (sameAccount ? 5 : 11)
            // A pair can be narrower than its first value alone. Try the pair first.
            let hasPartner = index + 1 < items.count && items[index + 1].provider.id == first.provider.id
            let values = hasPartner ? [first, items[index + 1]] : [first]
            var next = column(values, mark: mark, gap: gap)
            if hasPartner && used + next.totalWidth > width {
                next = column([first], mark: mark, gap: gap)
            }
            guard used + next.totalWidth <= width else { break }
            columns.append(next)
            used += next.totalWidth
            index += next.items.count
            if next.items.count < values.count { break }
        }
        return columns
    }
}
