import AppKit
import SwiftUI

@MainActor
enum MenuBarStripRenderer {
    static func image(for content: MenuBarContent) -> NSImage? {
        guard !content.isEmpty else { return content.updateAvailable ? appIconWithUpdateDot : nil }
        let columns = MenuBarStripLayout.columns(for: content)
        guard !columns.isEmpty else {
            let fallback = (content.updateAvailable ? appIconWithUpdateDot : appIcon).copy() as? NSImage
            fallback?.accessibilityDescription = content.accessibilityText
            return fallback
        }
        let colors = content.barColors
        if colors.mode != .monochrome, content.items.contains(where: { colors.color(for: $0) != nil }) {
            return coloredImage(columns: columns, content: content)
        }
        let renderer = ImageRenderer(content: MenuBarTextStrip(columns: columns, updateAvailable: content.updateAvailable))
        renderer.scale = 2
        guard let rendered = renderer.cgImage else { return nil }
        let cgImage = trimmedToVisibleContent(rendered) ?? rendered
        let image = NSImage(
            cgImage: cgImage,
            size: NSSize(width: CGFloat(cgImage.width) / renderer.scale, height: CGFloat(cgImage.height) / renderer.scale)
        )
        image.isTemplate = true
        image.accessibilityDescription = content.accessibilityText
        return image
    }

    /// A template image can't carry color, so a colored strip renders twice with one layout: a mask of
    /// everything but the colored segments, filled with the label color at draw time so it still follows
    /// the menu bar's light or dark look, and the colored segments on top.
    private static func coloredImage(columns: [MenuBarStripLayout.Column], content: MenuBarContent) -> NSImage? {
        let colors = content.barColors
        let mask = ImageRenderer(content: MenuBarTextStrip(columns: columns, updateAvailable: content.updateAvailable, layer: .mask(colors)))
        let color = ImageRenderer(content: MenuBarTextStrip(columns: columns, updateAvailable: content.updateAvailable, layer: .color(colors)))
        mask.scale = 2
        color.scale = 2
        guard let maskImage = mask.cgImage, let colorImage = color.cgImage else { return nil }
        let full = CGRect(x: 0, y: 0, width: maskImage.width, height: maskImage.height)
        let bounds = (visibleBounds(of: maskImage) ?? full).union(visibleBounds(of: colorImage) ?? full)
        guard let trimmedMask = maskImage.cropping(to: bounds), let trimmedColor = colorImage.cropping(to: bounds) else {
            return nil
        }
        let image = NSImage(size: NSSize(width: bounds.width / mask.scale, height: bounds.height / mask.scale), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            context.clip(to: rect, mask: trimmedMask)
            NSColor.labelColor.setFill()
            rect.fill()
            context.restoreGState()
            context.draw(trimmedColor, in: rect)
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = content.accessibilityText
        return image
    }

    static var appIcon: NSImage {
        ProviderMarks.image(for: "openusage", side: 18, inset: 0.08)
    }

    /// The app icon at the same size with a dot in its top-right corner, cut out of the mark so the two
    /// never touch.
    static var appIconWithUpdateDot: NSImage {
        let icon = appIcon
        let image = NSImage(size: icon.size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            icon.draw(in: rect)
            let dot = CGRect(x: rect.maxX - 5, y: rect.maxY - 5, width: 5, height: 5)
            context.setBlendMode(.clear)
            context.fillEllipse(in: dot.insetBy(dx: -1, dy: -1))
            context.setBlendMode(.normal)
            context.setFillColor(.black)
            context.fillEllipse(in: dot)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = String(localized: "Update available")
        return image
    }

    nonisolated static func trimmedToVisibleContent(_ image: CGImage) -> CGImage? {
        guard let bounds = visibleBounds(of: image) else { return nil }
        return image.cropping(to: bounds)
    }

    nonisolated static func visibleBounds(of image: CGImage) -> CGRect? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        var alpha = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &alpha, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width, maxX = -1, minY = height, maxY = -1
        for y in 0..<height {
            let row = y * width
            for x in 0..<width where alpha[row + x] != 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}

/// Which pass of the strip to draw. `.template` is the single monochrome render. A colored strip draws
/// `.mask` (everything but the colored lit segments) and `.color` (only those segments).
private enum StripLayer {
    case template
    case mask(GaugeColors)
    case color(GaugeColors)
}

private struct MenuBarTextStrip: View {
    private typealias Layout = MenuBarStripLayout
    let columns: [MenuBarStripLayout.Column]
    let updateAvailable: Bool
    var layer: StripLayer = .template

    /// The color pass keeps the layout but draws only the colored segments.
    private var inkOpacity: Double {
        if case .color = layer { return 0 }
        return 1
    }

    var body: some View {
        HStack(spacing: 0) {
            if updateAvailable {
                Image(nsImage: MenuBarStripRenderer.appIconWithUpdateDot)
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: Layout.markSize, height: Layout.markSize)
                    .opacity(inkOpacity)
            }
            ForEach(columns) { column in
                HStack(spacing: Layout.markGap) {
                    if let provider = column.mark { mark(provider).opacity(inkOpacity) }
                    VStack(alignment: .trailing, spacing: 0) {
                        ForEach(Array(column.items.enumerated()), id: \.element.id) { index, item in
                            line(item, lineMark: column.lineMarks?[index], in: column)
                                .frame(height: column.items.count == 2 ? 10 : nil)
                        }
                    }
                    .font(Font(column.font))
                    .frame(width: column.width, alignment: .trailing)
                }
                .padding(.leading, column.gap)
            }
        }
        .foregroundStyle(.black)
        .lineLimit(1)
        .fixedSize()
        .compositingGroup()
    }

    private func line(_ item: MenuBarContent.Item, lineMark: Provider?, in column: MenuBarStripLayout.Column) -> some View {
        HStack(spacing: Layout.lineGap) {
            if let lineMark {
                Image(nsImage: ProviderMarks.image(for: lineMark.icon, side: Layout.lineMarkSize, inset: 0.04))
                    .renderingMode(.template)
                    .opacity(inkOpacity)
            }
            Text(item.value).fixedSize()
                .frame(width: column.valueWidth, alignment: .trailing)
                .opacity(inkOpacity)
            if column.hasGauges {
                gauge(item, height: column.items.count == 2 ? 7 : 10)
            }
        }
    }

    /// Five segments beside a value with a limit. Anything above zero lights at least one, so a barely
    /// used window never reads as idle.
    private func gauge(_ item: MenuBarContent.Item, height: CGFloat) -> some View {
        let fraction = min(max(item.fraction ?? 0, 0), 1)
        let lit = fraction <= 0 ? 0 : max(1, Int((fraction * Double(Layout.segmentCount)).rounded()))
        return HStack(spacing: Layout.segmentSpacing) {
            ForEach(0..<Layout.segmentCount, id: \.self) { index in
                Rectangle()
                    .fill(segmentFill(lit: index < lit, item: item))
                    .frame(width: Layout.segmentWidth, height: height)
            }
        }
        .opacity(item.fraction == nil ? 0 : 1)
    }

    private func segmentFill(lit: Bool, item: MenuBarContent.Item) -> Color {
        let plain = Color.black.opacity(lit ? 1 : 0.3)
        switch layer {
        case .template:
            return plain
        case .mask(let colors):
            return lit && colors.color(for: item) != nil ? .clear : plain
        case .color(let colors):
            guard lit, let color = colors.color(for: item) else { return .clear }
            return color
        }
    }

    private func mark(_ provider: Provider) -> some View {
        let overhang = AccountBadge.overhang(for: provider.badge)
        return Image(nsImage: ProviderMarks.image(for: provider.icon, side: Layout.markSize, inset: 0.04))
            .renderingMode(.template)
            .overlay(alignment: .bottomTrailing) {
                if let badge = provider.badge {
                    AccountBadge(text: badge)
                        .offset(x: overhang.width, y: overhang.height)
                }
            }
            .compositingGroup()
            .padding(.trailing, overhang.width)
            .padding(.vertical, overhang.height)
    }
}
