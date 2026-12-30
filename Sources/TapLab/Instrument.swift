import Foundation

enum Mode: Int, CaseIterable {
    case fixed, varied, bounce
    var letter: String { ["A", "B", "C"][rawValue] }
    var title: String { ["Single", "Variation", "Press & Release"][rawValue] }
    var detail: String {
        ["Every key plays the same sound.",
         "Keys and Space each cycle through three sounds.",
         "Hear a second sound when you let go."][rawValue]
    }
}

struct Sample: Hashable {
    let space: Bool
    let release: Bool
    let index: Int
    var name: String {
        [space ? "space" : "key", release ? "up" : "down", String(index)].joined(separator: "-")
    }
    static var all: [Self] {
        [false, true].flatMap { space in
            [false, true].flatMap { up in
                (0..<3).map { Sample(space: space, release: up, index: $0) }
            }
        }
    }
}

struct Stroke: Hashable {
    let code: UInt16
    var virtual = false
}

// Only paired releases can play. Never store typed text or a history of presses.
struct Instrument {
    private var held: [Stroke: Sample] = [:]
    private var next = [false: 0, true: 0]
    var mode = Mode.bounce {
        didSet { reset() }
    }
    func isHeld(_ code: UInt16) -> Bool { held[Stroke(code: code)] != nil }
    var highlighted: Set<UInt16> { Set(held.keys.map { $0.code }) }

    mutating func reset() {
        held.removeAll()
        next = [false: 0, true: 0]
    }

    mutating func handle(_ stroke: Stroke, down: Bool, repeated: Bool = false) -> Sample? {
        if down {
            guard !repeated, held[stroke] == nil else { return nil }
            let space = mode != .fixed && stroke.code == 49
            let index = mode == .fixed ? 0 : next[space, default: 0]
            if mode != .fixed { next[space] = (index + 1) % 3 }
            let sample = Sample(space: space, release: false, index: index)
            held[stroke] = sample
            return sample
        }
        guard let original = held.removeValue(forKey: stroke), mode == .bounce else { return nil }
        return Sample(space: original.space, release: true, index: original.index)
    }
}
