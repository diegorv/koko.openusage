import SwiftUI

/// How the menu bar's segmented gauges are colored. Anything but `.monochrome` turns a gauge amber from
/// 80% used and red from 95% used.
enum MenuBarBarColors: String, Hashable, Sendable, CaseIterable {
    case monochrome
    case alertsOnly
    case provider
    case custom

    var label: String {
        switch self {
        case .monochrome: String(localized: "Monochrome")
        case .alertsOnly: String(localized: "Alerts Only")
        case .provider: String(localized: "Provider Colors")
        case .custom: String(localized: "Custom")
        }
    }
}

/// The chosen gauge coloring plus the `.custom` color, as a 0xRRGGBB value.
struct GaugeColors: Equatable, Sendable {
    var mode: MenuBarBarColors
    var custom: UInt32

    static let defaultCustom: UInt32 = 0x0A84FF
    static let monochrome = GaugeColors(mode: .monochrome, custom: defaultCustom)

    /// The lit-segment color for a reading, or nil for the menu bar's own text color.
    func color(for item: MenuBarContent.Item) -> Color? {
        guard mode != .monochrome, let used = item.usedFraction else { return nil }
        if used >= 0.95 { return Color(red: 224 / 255, green: 80 / 255, blue: 80 / 255) }
        if used >= 0.80 { return Color(red: 224 / 255, green: 160 / 255, blue: 48 / 255) }
        switch mode {
        case .monochrome, .alertsOnly: return nil
        case .provider: return ProviderPalette.color(for: item.provider.kind)
        case .custom: return Self.color(custom)
        }
    }

    static func color(_ value: UInt32) -> Color {
        Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    /// The 0xRRGGBB value of a picked color, in sRGB.
    static func value(of color: Color) -> UInt32 {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return defaultCustom }
        func byte(_ component: CGFloat) -> UInt32 { UInt32((min(max(component, 0), 1) * 255).rounded()) }
        return byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent)
    }
}
