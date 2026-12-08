import XCTest
@testable import OpenUsage

@MainActor
final class TelemetryRecorderTests: XCTestCase {
    private let snapshot = TelemetryConfigSnapshot(
        accounts: [Account(kind: .claude, label: "Claude"), Account(kind: .codex, label: "Codex")],
        enabledMetricIDs: ["claude.session", "codex.weekly"],
    )

    func testProviderAccountsEmitOncePerDayAcrossRestartsAndReflectCurrentAccounts() throws {
        let sink = RecordingTelemetrySink()
        let defaults = isolatedDefaults()
        var clock = day(25)
        let recorder = TelemetryRecorder(sink: sink, defaults: defaults, snapshot: { self.snapshot }, now: { clock })
        recorder.setEnabled(true)
        recorder.tick()
        recorder.tick()

        let restarted = TelemetryRecorder(
            sink: sink,
            defaults: defaults,
            snapshot: { TelemetryConfigSnapshot(accounts: [], enabledMetricIDs: []) },
            now: { clock }
        )
        restarted.tick()
        XCTAssertEqual(sink.events.map(\.name), ["app_daily_active", "provider_accounts_daily"])

        clock = day(26)
        restarted.tick()
        XCTAssertEqual(sink.events.map(\.name), [
            "app_daily_active", "provider_accounts_daily", "app_daily_active", "provider_accounts_daily"
        ])
        let latest = try XCTUnwrap(sink.events(named: "provider_accounts_daily").last)
        XCTAssertEqual(latest["install_id"] as? String, recorder.installID)
        XCTAssertTrue(try XCTUnwrap(latest["providers"] as? [[String: Any]]).isEmpty)
    }

    func testTelemetryStartsOffAndSendsNothing() {
        let sink = RecordingTelemetrySink()
        let recorder = TelemetryRecorder(sink: sink, defaults: isolatedDefaults(), snapshot: { self.snapshot }, now: { self.day(25) })
        XCTAssertFalse(recorder.isEnabled, "a fresh install must not share anything")
        recorder.tick()
        XCTAssertTrue(sink.events.isEmpty, "the daily ping must not go out while telemetry is off")
    }

    func testTurningTelemetryOffStopsTheDailyPingToo() {
        let sink = RecordingTelemetrySink()
        var clock = day(25)
        let recorder = TelemetryRecorder(sink: sink, defaults: isolatedDefaults(), snapshot: { self.snapshot }, now: { clock })
        recorder.setEnabled(true)
        recorder.tick()
        XCTAssertEqual(sink.events.map(\.name), ["app_daily_active", "provider_accounts_daily"])
        let active = sink.events(named: "app_daily_active")
        XCTAssertEqual(active[0]["install_id"] as? String, recorder.installID)
        XCTAssertEqual(active[0]["enabled_providers"] as? [String], ["claude", "codex"])

        recorder.setEnabled(false)
        clock = day(26)
        recorder.tick()
        XCTAssertEqual(sink.events.count, 2, "nothing more goes out once telemetry is turned off")
        XCTAssertFalse(recorder.isEnabled, "the opt-out must persist")
    }

    func testAStoredOptOutIsNotFlippedOn() {
        let defaults = isolatedDefaults()
        defaults.set(false, forKey: "enabled")
        let sink = RecordingTelemetrySink()
        let recorder = TelemetryRecorder(sink: sink, defaults: defaults, snapshot: { self.snapshot }, now: { self.day(25) })
        XCTAssertFalse(recorder.isEnabled)
        recorder.tick()
        XCTAssertTrue(sink.events.isEmpty)
    }

    func testTheLaunchSinkStartsPostHogOnlyWhenTelemetryIsOn() {
        // PostHog's own crash autocapture arms when its SDK is set up, so a disabled launch must not create it.
        XCTAssertTrue(TelemetryRecorder.launchSink(enabled: false) is NoopTelemetrySink)
    }

    private func day(_ d: Int) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 6; c.day = d; c.hour = 12
        return Calendar.current.date(from: c)!
    }

}
