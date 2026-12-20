import XCTest
import AVFoundation
@testable import TapLab

final class InstrumentTests: XCTestCase {
    func testFixed() {
        var instrument = Instrument()
        instrument.mode = .fixed
        for code: UInt16 in [0, 49, 36] {
            let stroke = Stroke(code: code)
            XCTAssertEqual(instrument.handle(stroke, down: true)?.name, "key-down-0")
            XCTAssertNil(instrument.handle(stroke, down: false))
        }
    }

    func testRoundRobin() {
        var i = Instrument()
        i.mode = .varied
        for code: UInt16 in [49, 2] {
            let stroke = Stroke(code: code)
            for n in 0..<7 {
                let sample = i.handle(stroke, down: true)
                XCTAssertEqual(sample?.index, n % 3)
                XCTAssertEqual(sample?.space, code == 49)
                XCTAssertNil(i.handle(stroke, down: false))
            }
        }
    }

    func testMatchingAndRepetition() {
        var i = Instrument()
        let a = Stroke(code: 0), space = Stroke(code: 49), b = Stroke(code: 11)
        XCTAssertNil(i.handle(a, down: true, repeated: true))
        XCTAssertEqual(i.handle(a, down: true)?.name, "key-down-0")
        XCTAssertNil(i.handle(a, down: true))
        XCTAssertNil(i.handle(a, down: true, repeated: true))
        XCTAssertEqual(i.handle(space, down: true)?.name, "space-down-0")
        XCTAssertEqual(i.handle(b, down: true)?.name, "key-down-1")
        XCTAssertEqual(i.highlighted.count, 3)
        XCTAssertEqual(i.handle(space, down: false)?.name, "space-up-0")
        XCTAssertEqual(i.handle(a, down: false)?.name, "key-up-0")
        XCTAssertEqual(i.handle(b, down: false)?.name, "key-up-1")
        XCTAssertNil(i.handle(a, down: false))
        XCTAssertTrue(i.highlighted.isEmpty)
    }

    func testModeAndFocusChanges() {
        var i = Instrument()
        let s = Stroke(code: 49)
        let virtual = Stroke(code: 49, virtual: true)
        XCTAssertNotNil(i.handle(s, down: true))
        XCTAssertNotNil(i.handle(virtual, down: true))
        XCTAssertNotNil(i.handle(virtual, down: false))
        XCTAssertTrue(i.highlighted.contains(49))
        i.reset()
        XCTAssertNil(i.handle(s, down: false))
        _ = i.handle(s, down: true)
        i.mode = .fixed
        XCTAssertTrue(i.highlighted.isEmpty)
        XCTAssertNil(i.handle(s, down: false))
    }

    func testAssets() throws {
        XCTAssertEqual(Tone.allCases.count, 6)
        for tone in Tone.allCases { try checkBank(tone) }
    }

    private func checkBank(_ tone: Tone) throws {
        let bank = try SoundBank.load(tone)
        XCTAssertEqual(bank.count, 12)
        for (_, clip) in bank {
            let data = try XCTUnwrap(clip.floatChannelData?[0])
            let values = UnsafeBufferPointer(start: data, count: Int(clip.frameLength)).map { abs($0) }
            XCTAssertGreaterThan(values.prefix(144).max()!, 0.005)
            XCTAssertLessThan(values.max()!, 0.51)
            XCTAssertLessThan(values.last!, 0.002)
        }
    }
}
