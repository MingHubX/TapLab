import XCTest
import AVFoundation
import Carbon
import SwiftUI
@testable import TapLab

final class RenderTests: XCTestCase {
    private var output: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".build")
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }

    @MainActor
    func testOfflinePlayback() async throws {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 480)
        let rack = AudioRack(engine: engine)
        rack.start()
        XCTAssertTrue(engine.isRunning)
        let file = try AVAudioFile(forWriting: output.appendingPathComponent("TapLab-ABC.wav"),
                                   settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000,
                                              AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16])
        let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480)!
        var instrument = Instrument()
        let taps: [(Int, UInt16, Int)] = [(12, 1, 10), (35, 1, 10), (58, 1, 10), (81, 49, 35),
                                         (145, 0, 7), (154, 2, 9), (164, 1, 9), (173, 3, 8),
                                         (185, 49, 12), (206, 7, 10), (215, 8, 8), (225, 11, 8)]
        for mode in Mode.allCases {
            instrument.mode = mode
            var peaks: [Float] = []
            for frame in 0..<260 {
                for (on, code, length) in taps where frame == on || frame == on + length {
                    if let sample = instrument.handle(Stroke(code: code), down: frame == on) {
                        rack.play(sample, gain: sample.release ? 0.5 : 1)
                    }
                }
                let status = try engine.renderOffline(480, to: block)
                XCTAssertEqual(status, .success)
                try file.write(from: block)
                let peak = UnsafeBufferPointer(start: block.floatChannelData![0], count: 480).map { abs($0) }.max()!
                peaks.append(peak)
            }
            for (on, _, _) in taps { XCTAssertGreaterThan(peaks[on...on+2].max()!, 0.015) }
            XCTAssertLessThan(peaks.max()!, 0.98)
            let rebound = peaks[116...120].max()!
            if mode == .bounce { XCTAssertGreaterThan(rebound, 0.02) }
            else { XCTAssertLessThan(rebound, 0.001) }
            XCTAssertLessThan(peaks[245...].max()!, 0.001)
        }
        rack.pause()
        XCTAssertFalse(engine.isRunning)
    }

    private func peakOver100ms(_ engine: AVAudioEngine) throws -> Float {
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 480))
        var peak: Float = 0
        for _ in 0..<10 {
            let result = try engine.renderOffline(480, to: block)
            XCTAssertEqual(result, .success)
            let channel = try XCTUnwrap(block.floatChannelData?[0])
            for sample in UnsafeBufferPointer(start: channel, count: Int(block.frameLength)) {
                peak = max(peak, abs(sample))
            }
        }
        return peak
    }

    @MainActor
    func testToneChangeAndMuteDiscardPendingAudio() async throws {
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 480)
        let rack = AudioRack(engine: engine)
        rack.start()
        defer { rack.pause() }
        let sample = Sample(space: false, release: false, index: 0)

        rack.play(sample, gain: 1)
        try rack.select(.red)
        XCTAssertLessThan(try peakOver100ms(engine), 0.001)
        rack.play(sample, gain: 1)
        XCTAssertGreaterThan(try peakOver100ms(engine), 0.01)

        rack.play(sample, gain: 1)
        rack.volume = 0
        rack.play(sample, gain: 1)
        rack.volume = 0.65
        XCTAssertLessThan(try peakOver100ms(engine), 0.001)
        rack.play(sample, gain: 1)
        XCTAssertGreaterThan(try peakOver100ms(engine), 0.01)
    }

    @MainActor
    func testCommandAudioInWindowAndBackground() async throws {
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 480)
        let rack = AudioRack(engine: engine)
        let suite = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let input = TestSource()
        input.authorized = true
        let studio = Studio(defaults: defaults, rack: rack, source: input)
        studio.select(.red, audition: false)
        studio.setForeground(true)
        studio.enableGlobal(true)
        defer {
            studio.enableGlobal(false)
            rack.pause()
        }

        for foreground in [true, false] {
            studio.setForeground(foreground)
            for code in [UInt16(kVK_Command), UInt16(kVK_RightCommand)] {
                input.send?(.flagsChanged, code, .maskCommand, false)
                if foreground { studio.modifierChanged(code, flags: .command) }
                XCTAssertEqual(studio.keys.contains(code), foreground)
                XCTAssertGreaterThan(try peakOver100ms(engine), 0.01, "Press \(code)")
                XCTAssertLessThan(try peakOver100ms(engine), 0.001, "Held \(code)")

                input.send?(.flagsChanged, code, [], false)
                if foreground { studio.modifierChanged(code, flags: []) }
                XCTAssertTrue(studio.keys.isEmpty)
                XCTAssertGreaterThan(try peakOver100ms(engine), 0.01, "Release \(code)")
            }
        }
    }

    @MainActor
    func testPanelLayout() async throws {
        _ = NSApplication.shared
        let suite = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let studio = Studio(defaults: defaults, source: TestSource())
        studio.restore()
        defer { studio.global.enable(false) }
        let url = output.deletingLastPathComponent().appendingPathComponent("Tools/Info.plist")
        let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let version = try XCTUnwrap((info as? [String: Any])?["CFBundleShortVersionString"] as? String)
        func render(_ file: String, _ size: CGSize, _ appearance: NSAppearance.Name) throws {
            let host = NSHostingView(rootView: Panel(studio: studio, version: version))
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                                  backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.bounds.size, size)
            let editor = try XCTUnwrap(studio.editor)
            XCTAssertEqual(editor.accessibilityLabel(), "Typing Area")
            XCTAssertGreaterThan(editor.bounds.width, 400)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: output.appendingPathComponent(file))
        }
        try render("Panel.png", Panel.initialSize, .aqua)
        studio.select(.red, audition: false)
        try render("Panel-Dark.png", Panel.initialSize, .darkAqua)
        studio.select(.magnetic, audition: false)
        studio.mode = .varied
        try render("Panel-Compact.png", CGSize(width: Panel.minimumSize.width, height: 690), .aqua)
        studio.enableGlobal(true)
        try render("Panel-Permission.png", Panel.minimumSize, .accessibilityHighContrastDarkAqua)
        XCTAssertEqual(studio.globalState, .permission)
    }

    func testWaveformsUseBundledAudio() throws {
        for tone in Tone.allCases {
            let library = try XCTUnwrap(SampleEnvelope.library[tone])
            for sample in Sample.all where !sample.space {
                let profile = try XCTUnwrap(library[sample])
                XCTAssertEqual(profile.heights.count, SampleEnvelope.bands)
                XCTAssertTrue(profile.heights.allSatisfy { (0...1).contains($0) })
                XCTAssertTrue(profile.heights.contains { $0 > 0.1 })
            }
        }
    }
}

extension RenderTests {
    @MainActor
    func testToneComparison() async throws {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 480)
        let rack = AudioRack(engine: engine)
        let suite = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let studio = Studio(defaults: defaults, rack: rack)
        studio.select(.blue, audition: false)
        rack.start()
        XCTAssertTrue(engine.isRunning)
        let file = try AVAudioFile(forWriting: output.appendingPathComponent("TapLab-Tones.wav"),
                                   settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000,
                                              AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16])
        let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480)!
        let hits: [(Int, UInt16)] = [(10,0), (36,0), (61,0), (85,49), (118,1),
                                    (126,2), (136,3), (144,4), (154,49), (168,5)]
        var signatures = Set<[Float]>()
        for tone in Tone.allCases {
            studio.select(tone, audition: false)
            XCTAssertNil(studio.toneError)
            XCTAssertEqual(rack.tone, tone)
            var peaks: [Float] = []
            for frame in 0..<200 {
                for (start, code) in hits {
                    if frame == start { studio.hit(code, down: true) }
                    if frame == start + 9 { studio.hit(code, down: false) }
                }
                let status = try engine.renderOffline(480, to: block)
                XCTAssertEqual(status, .success)
                try file.write(from: block)
                let peak = UnsafeBufferPointer(start: block.floatChannelData![0], count: 480).map { abs($0) }.max()!
                peaks.append(peak)
            }
            for (start, code) in hits {
                XCTAssertGreaterThan(peaks[start...start+1].max()!, 0.02,
                                     "\(tone) key \(code) at \(start * 10) ms, peaks \(peaks[start...start+3])")
            }
            XCTAssertGreaterThan(peaks[19...20].max()!, 0.01, "\(tone) first release")
            XCTAssertLessThan(peaks.max()!, 0.98)
            XCTAssertEqual(peaks[198], 0, accuracy: 0.00001)
            signatures.insert(peaks)
        }
        XCTAssertEqual(signatures.count, Tone.allCases.count)
        rack.pause()
    }

    @MainActor
    func testSwitchWhileHoldingAndCancelPreview() async throws {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4800)
        let rack = AudioRack(engine: engine)
        let suite = "TapLab-test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let studio = Studio(defaults: defaults, rack: rack)
        rack.start()
        studio.hit(49, down: true)
        XCTAssertTrue(studio.keys.contains(49))
        for tone in Tone.allCases { studio.select(tone) }
        XCTAssertTrue(studio.keys.isEmpty)
        let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
        _ = try engine.renderOffline(4800, to: block)
        studio.select(.red, audition: false)
        studio.hit(49, down: false)
        try await Task.sleep(for: .milliseconds(150))
        _ = try engine.renderOffline(4800, to: block)
        let values = UnsafeBufferPointer(start: block.floatChannelData![0], count: 4800)
        XCTAssertLessThan(values.map { abs($0) }.max()!, 0.0001)
        rack.pause()
    }
}
