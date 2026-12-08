import SwiftUI
import XCTest
@testable import OpenUsage

/// Gauge coloring: monochrome never colors, every other mode turns amber at 80% used and red at 95% used,
/// whatever the used/left display mode.
final class MenuBarGaugeColorsTests: XCTestCase {
    private let claude = Provider(id: "claude@1", kind: .claude)

    private func item(used: Double) -> MenuBarContent.Item {
        MenuBarContent.Item(id: "s", provider: claude, label: "Session", value: "", fraction: 1 - used, usedFraction: used)
    }

    private let amber = Color(red: 224 / 255, green: 160 / 255, blue: 48 / 255)
    private let red = Color(red: 224 / 255, green: 80 / 255, blue: 80 / 255)

    func testMonochromeNeverColors() {
        XCTAssertNil(GaugeColors(mode: .monochrome, custom: 0xFF0000).color(for: item(used: 0.99)))
    }

    func testAlertsOnlyColorsNearTheLimit() {
        let colors = GaugeColors(mode: .alertsOnly, custom: 0)
        XCTAssertNil(colors.color(for: item(used: 0.79)))
        XCTAssertEqual(colors.color(for: item(used: 0.80)), amber)
        XCTAssertEqual(colors.color(for: item(used: 0.95)), red)
    }

    func testCustomUsesTheChosenColorBelowTheAlerts() {
        let colors = GaugeColors(mode: .custom, custom: 0x00FF00)
        XCTAssertEqual(colors.color(for: item(used: 0.10)), Color(red: 0, green: 1, blue: 0))
        XCTAssertEqual(colors.color(for: item(used: 0.96)), red)
    }

    func testProviderUsesItsBrandColor() {
        XCTAssertEqual(GaugeColors(mode: .provider, custom: 0).color(for: item(used: 0.10)), ProviderPalette.color(for: .claude))
    }

    @MainActor
    func testTheChoiceIsSavedAndStartsMonochrome() {
        let defaults = isolatedDefaults()
        let store = WidgetDataStore.forTesting([], registry: .mock, defaults: defaults)
        XCTAssertEqual(store.menuBarGaugeColors, GaugeColors(mode: .monochrome, custom: GaugeColors.defaultCustom))
        store.menuBarBarColors = .custom
        store.menuBarCustomColor = 0x123456
        let reloaded = WidgetDataStore.forTesting([], registry: .mock, defaults: defaults)
        XCTAssertEqual(reloaded.menuBarGaugeColors, GaugeColors(mode: .custom, custom: 0x123456))
    }

    @MainActor
    func testAColoredStripKeepsItsLayoutAndIsNotATemplate() throws {
        let content = MenuBarContent(items: [item(used: 0.5)])
        let mono = try XCTUnwrap(MenuBarStripRenderer.image(for: content))
        var colored = content
        colored.barColors = GaugeColors(mode: .provider, custom: 0)
        let tinted = try XCTUnwrap(MenuBarStripRenderer.image(for: colored))
        XCTAssertTrue(mono.isTemplate)
        XCTAssertFalse(tinted.isTemplate)
        XCTAssertEqual(tinted.size, mono.size)
    }
}
