import XCTest
import Carbon
import CoreGraphics
import IOKit.hidsystem
@testable import TapLab

@MainActor
final class TestSource: KeyboardSource {
    var authorized = false
    var secure = false
    var running = false
    var canStart = true
    var requests = 0
    var starts = 0
    var send: ((CGEventType, UInt16, CGEventFlags, Bool) -> Void)?
    func request() { requests += 1 }
    func start(_ receive: @escaping (CGEventType, UInt16, CGEventFlags, Bool) -> Void) -> Bool {
        starts += 1
        running = canStart
        send = receive
        return running
    }
    func stop() { running = false; send = nil }
}

final class GlobalSoundTests: XCTestCase {
    @MainActor
    func testRestoreWithRevokedAccessWaitsForExplicitRetry() async throws {
        let suite = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "playInOtherApps")
        defaults.set(0.42, forKey: "level")
        defaults.set(true, forKey: "countInOtherApps")
        defaults.set(["total": 15], forKey: "dailyKeyPresses")
        let source = TestSource()
        let studio = Studio(defaults: defaults, source: source)
        studio.restore()
        defer { studio.enableGlobal(false) }
        XCTAssertEqual(studio.globalState, .permission)
        XCTAssertEqual(source.requests, 0)
        XCTAssertFalse(source.running)
        XCTAssertEqual(studio.level, 0.42)
        XCTAssertNil(defaults.object(forKey: "dailyKeyPresses"))
        XCTAssertNil(defaults.object(forKey: "countInOtherApps"))
        studio.global.refresh(ask: true)
        XCTAssertEqual(source.requests, 1)
    }

    @MainActor
    func testOptInRevokeAndRetry() async {
        let input = TestSource()
        let sound = GlobalSound(source: input)
        sound.refresh()
        XCTAssertEqual(input.requests, 0)
        XCTAssertEqual(sound.state, .off)
        sound.enable(true, ask: true)
        XCTAssertEqual(input.requests, 1)
        XCTAssertEqual(sound.state, .permission)
        XCTAssertEqual(input.starts, 0)
        sound.refresh()
        XCTAssertEqual(input.requests, 1)
        sound.refresh(ask: true)
        XCTAssertEqual(input.requests, 2)
        input.authorized = true
        input.canStart = false
        sound.refresh()
        XCTAssertEqual(sound.state, .unavailable)
        XCTAssertNil(input.send)
        input.canStart = true
        sound.refresh()
        sound.refresh()
        XCTAssertEqual(input.starts, 2)
        XCTAssertEqual(sound.state, .playing)
        input.authorized = false
        sound.refresh()
        XCTAssertNil(input.send)
        XCTAssertEqual(sound.state, .permission)
        XCTAssertEqual(input.requests, 2)
        sound.enable(false)
        input.authorized = true
        sound.refresh()
        XCTAssertEqual(sound.state, .off)
        XCTAssertFalse(input.running)
    }

    @MainActor
    func testForegroundAndChordsDoNotDoublePlay() async {
        let input = TestSource()
        input.authorized = true
        let sound = GlobalSound(source: input)
        var clips: [String] = []
        sound.onSound = { clips.append($0.name) }
        sound.enable(true, ask: true)
        XCTAssertEqual(input.requests, 0)
        sound.foreground = true
        input.send?(.keyDown, 49, [], false)
        sound.foreground = false
        input.send?(.keyUp, 49, [], false)
        input.send?(.keyDown, 0, .maskCommand, false)
        input.send?(.keyUp, 0, [], false)
        XCTAssertTrue(clips.isEmpty)
        input.send?(.keyDown, 49, [], false)
        input.send?(.keyDown, 49, [], true)
        input.send?(.keyDown, 0, [], false)
        input.send?(.keyUp, 49, [], false)
        input.send?(.keyUp, 0, [], false)
        XCTAssertEqual(clips, ["space-down-0", "key-down-0", "space-up-0", "key-up-0"])
        sound.mode = .fixed
        input.send?(.keyDown, 49, [], false)
        input.send?(.keyUp, 49, [], false)
        XCTAssertEqual(clips.count, 5)
        XCTAssertEqual(clips.last, "key-down-0")
        sound.enable(false)
    }

    @MainActor
    func testCommandSoundForBothSidesAndShortcuts() async {
        let input = TestSource()
        input.authorized = true
        let sound = GlobalSound(source: input)
        var clips: [String] = []
        sound.onSound = { clips.append($0.name) }
        sound.enable(true)
        defer { sound.enable(false) }

        let left = UInt16(kVK_Command)
        let right = UInt16(kVK_RightCommand)
        let leftOnly = CGEventFlags(rawValue: UInt64(NX_COMMANDMASK | NX_DEVICELCMDKEYMASK))
        let both = leftOnly.union(CGEventFlags(rawValue: UInt64(NX_DEVICERCMDKEYMASK)))
        input.send?(.flagsChanged, left, leftOnly, false)
        input.send?(.flagsChanged, right, both, false)
        input.send?(.flagsChanged, right, leftOnly, false)
        input.send?(.keyDown, UInt16(kVK_ANSI_C), leftOnly, false)
        input.send?(.keyUp, UInt16(kVK_ANSI_C), leftOnly, false)
        input.send?(.flagsChanged, left, [], false)
        XCTAssertEqual(clips, ["key-down-0", "key-down-1", "key-up-1", "key-up-0"])

        clips.removeAll()
        sound.mode = .fixed
        input.send?(.flagsChanged, right, .maskCommand, false)
        input.send?(.flagsChanged, right, [], false)
        XCTAssertEqual(clips, ["key-down-0"])
    }

    @MainActor
    func testControlKeysOverlapAndShortcutLettersStaySilent() async {
        let input = TestSource()
        input.authorized = true
        let sound = GlobalSound(source: input)
        var clips: [String] = []
        sound.onSound = { clips.append($0.name) }
        sound.enable(true)
        defer { sound.enable(false) }

        let left = UInt16(kVK_Control)
        let right = UInt16(kVK_RightControl)
        let rightOnly = CGEventFlags(rawValue: UInt64(NX_CONTROLMASK | NX_DEVICERCTLKEYMASK))
        let both = rightOnly.union(CGEventFlags(rawValue: UInt64(NX_DEVICELCTLKEYMASK)))
        input.send?(.flagsChanged, right, rightOnly, false)
        input.send?(.flagsChanged, left, both, false)
        input.send?(.keyDown, UInt16(kVK_ANSI_C), both, false)
        input.send?(.keyUp, UInt16(kVK_ANSI_C), both, false)
        input.send?(.flagsChanged, left, rightOnly, false)
        input.send?(.flagsChanged, right, [], false)
        XCTAssertEqual(clips, ["key-down-0", "key-down-1", "key-up-1", "key-up-0"])

        // Some devices expose only the aggregate Control flag.
        clips.removeAll()
        input.send?(.flagsChanged, left, .maskControl, false)
        sound.muted = true
        sound.muted = false
        input.send?(.flagsChanged, left, [], false)
        input.send?(.flagsChanged, right, .maskControl, false)
        input.send?(.flagsChanged, right, [], false)
        XCTAssertEqual(clips, ["key-down-2", "key-down-0", "key-up-0"])
    }

    @MainActor
    func testPauseResumeAndDroppedTap() async {
        let input = TestSource()
        input.authorized = true
        let sound = GlobalSound(source: input)
        var count = 0
        sound.onSound = { _ in count += 1 }
        sound.enable(true)
        input.send?(.keyDown, 0, [], false)
        sound.muted = true
        XCTAssertEqual(sound.state, .muted)
        XCTAssertNil(input.send)
        sound.muted = false
        input.send?(.keyUp, 0, [], false)
        XCTAssertEqual(count, 1)
        input.running = false
        sound.refresh()
        XCTAssertEqual(input.starts, 3)
        input.send?(.flagsChanged, 56, .maskShift, false)
        input.send?(.flagsChanged, 56, [], false)
        XCTAssertEqual(count, 3)
        input.secure = true
        sound.refresh()
        XCTAssertEqual(sound.state, .secure)
        XCTAssertNil(input.send)
        input.secure = false
        sound.refresh()
        XCTAssertTrue(input.running)
        sound.enable(false)
        XCTAssertNil(input.send)
    }

    @MainActor
    func testMuteSurvivesGlobalEnableAndRestore() async throws {
        let name = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let keys = TestSource()
        keys.authorized = true
        let studio = Studio(defaults: defaults, source: keys)
        studio.select(.black, audition: false)
        studio.mode = .varied
        studio.level = 0.37
        studio.rebound = 0.22
        studio.muted = true
        studio.enableGlobal(true)
        XCTAssertEqual(studio.globalState, .muted)
        XCTAssertFalse(keys.running)
        studio.global.enable(false)
        let reopened = Studio(defaults: defaults, source: keys)
        reopened.restore()
        XCTAssertEqual(reopened.tone, .black)
        XCTAssertEqual(reopened.mode, .varied)
        XCTAssertEqual(reopened.level, 0.37)
        XCTAssertEqual(reopened.rebound, 0.22)
        XCTAssertTrue(reopened.muted)
        XCTAssertFalse(keys.running)
        XCTAssertEqual(reopened.globalState, .muted)
        reopened.enableGlobal(false)
        reopened.muted = false
        reopened.level = 0
        reopened.enableGlobal(true)
        XCTAssertEqual(reopened.level, 0)
        XCTAssertFalse(keys.running)
        reopened.level = 0.65
        XCTAssertTrue(keys.running)
        reopened.enableGlobal(false)
        XCTAssertFalse(keys.running)
    }
}
