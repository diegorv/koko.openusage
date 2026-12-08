import SwiftUI

/// One brand tint per provider, for the menu bar's Provider Colors gauges. Brands whose color is black
/// or gray use a mid gray that reads on both a light and a dark menu bar.
enum ProviderPalette {
    static func color(for kind: ProviderKind) -> Color {
        switch kind {
        case .claude: hex(0xDE7356)
        case .codex: hex(0x10A37F)
        case .cursor: hex(0x8E8E93)
        case .amp: hex(0xF34E3F)
        case .antigravity: hex(0x4285F4)
        case .copilot: hex(0xA855F7)
        case .devin: hex(0x2F80ED)
        case .grok: hex(0x98989D)
        case .muse: hex(0xFF9F0A)
        case .ollama: hex(0xAEAEB2)
        case .opencodeGo: hex(0x8E8E93)
        case .openrouter: hex(0x6467F2)
        case .zai: hex(0x6E6E73)
        }
    }

    private static func hex(_ value: UInt32) -> Color { GaugeColors.color(value) }
}
