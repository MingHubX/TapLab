import SwiftUI
import AVFoundation

extension Color {
    init(hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

enum Palette {
    static var canvas: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return dark ? NSColor(srgbRed: 24/255, green: 27/255, blue: 34/255, alpha: 1)
                        : NSColor(srgbRed: 245/255, green: 247/255, blue: 251/255, alpha: 1)
        }
    }
    static func quiet(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0xB7C1D2 : 0x525E72)
    }
    static func ink(_ scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? 0xF3F5FB : 0x192133)
    }
}

extension Tone {
    func tint(_ scheme: ColorScheme) -> Color {
        let night = scheme == .dark
        return switch self {
        case .blue: Color(hex: night ? 0x92B6FF : 0x2852C5)
        case .red: Color(hex: night ? 0xFF98A4 : 0xB73449)
        case .brown: Color(hex: night ? 0xF4B788 : 0x884820)
        case .black: Color(hex: night ? 0xC4CEDC : 0x303846)
        case .silent: Color(hex: night ? 0x75DEBC : 0x146956)
        case .magnetic: Color(hex: night ? 0xCEABFF : 0x7040AC)
        }
    }

    var character: String {
        switch self {
        case .blue: "A bright click with a crisp return."
        case .red: "A smooth tap with a light return."
        case .brown: "A mellow click with a soft thump."
        case .black: "A deep, rounded knock."
        case .silent: "A quiet tap with a muted return."
        case .magnetic: "A short, resonant tap modeled on Red."
        }
    }
}

// A top view of a switch stem. The housing stays neutral as the stem changes.
private struct SwitchStem: View {
    let tone: Tone
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dye = tone.tint(scheme)
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(dye.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(dye.opacity(0.36)))
            HStack {
                Capsule().frame(width: 2, height: 9)
                Spacer()
                Capsule().frame(width: 2, height: 9)
            }.padding(.horizontal, 2).foregroundStyle(dye.opacity(0.5))
            RoundedRectangle(cornerRadius: 3).fill(dye.gradient).frame(width: 14, height: 14)
            Image(systemName: "plus").font(.system(size: 10, weight: .heavy))
                .foregroundStyle(scheme == .dark ? Color.black : .white)
        }.frame(width: 26, height: 26).accessibilityHidden(true)
    }
}

struct SwitchButtonStyle: ButtonStyle {
    let tone: Tone
    let selected: Bool
    let compact: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let accent = tone.tint(scheme)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: compact ? 5 : 9) {
            SwitchStem(tone: tone)
                .overlay(alignment: .topTrailing) {
                    if selected && compact {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .background(scheme == .dark ? Color.black : .white, in: Circle())
                            .offset(x: 4, y: -4)
                    }
                }
            configuration.label.font(.system(size: 13, weight: selected ? .semibold : .medium))
                .lineLimit(1).fixedSize()
            if selected && !compact {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .foregroundStyle(selected ? accent : Palette.ink(scheme))
        .background(scheme == .dark ? Color(hex: 0x252A34) : Color.white, in: shape)
        .overlay {
            shape.fill(accent.opacity(configuration.isPressed ? 0.15 : selected ? 0.055 : 0))
            shape.strokeBorder(selected ? accent : Color.primary.opacity(contrast == .increased ? 0.62 : 0.12),
                               lineWidth: selected ? 2 : 1)
        }
        .contentShape(shape)
    }
}

// Peak envelopes of the bundled clips. No microphone or keystroke history.
struct SampleEnvelope {
    static let bands = 64
    let heights: [CGFloat]

    init?(_ buffer: AVAudioPCMBuffer) {
        let count = Int(buffer.frameLength)
        guard count >= Self.bands, let channel = buffer.floatChannelData?[0] else { return nil }
        let samples = UnsafeBufferPointer(start: channel, count: count)
        heights = (0..<Self.bands).map { index in
            let start = index * count / Self.bands
            let end = (index + 1) * count / Self.bands
            let peak = samples[start..<end].reduce(Float.zero) { max($0, abs($1)) }
            return CGFloat(min(1, sqrt(peak * 2)))
        }
    }

    // Calculate only once and release the temporary PCM buffers.
    static let library: [Tone: [Sample: Self]] = {
        var result: [Tone: [Sample: Self]] = [:]
        for tone in Tone.allCases {
            guard let bank = try? SoundBank.load(tone) else { continue }
            result[tone] = bank.filter { !$0.key.space }.compactMapValues { Self($0) }
        }
        return result
    }()
}

struct SwitchPreview: View {
    let tone: Tone
    let mode: Mode
    let compact: Bool
    let pressed: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tone.title + " Switch")
                    .font(.system(size: compact ? 28 : 34, weight: .bold, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Text(tone.character).font(.system(size: compact ? 13 : 15))
                    .foregroundStyle(Palette.quiet(scheme))
            }
            .frame(width: compact ? 250 : 295, alignment: .leading)
            HStack(spacing: compact ? 12 : 24) {
                switch mode {
                case .fixed:
                    trace("Press", index: 0)
                case .varied:
                    ForEach(0..<3) { index in
                        trace("Press \(index + 1)", index: index)
                    }
                case .bounce:
                    trace("Press", index: 0)
                    trace("Release", index: 0, release: true)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sample waveforms")
            .accessibilityValue(mode.detail)
            .help("Waveforms from the selected switch’s recordings")
        }
    }

    @ViewBuilder
    private func trace(_ label: String, index: Int, release: Bool = false) -> some View {
        let key = Sample(space: false, release: release, index: index)
        if let envelope = SampleEnvelope.library[tone]?[key] {
            let color = tone.tint(scheme)
            let highlight = pressed && !release && mode != .varied
            VStack(spacing: 5) {
                Canvas { context, size in
                    let step = size.width / CGFloat(envelope.heights.count)
                    var path = Path()
                    for (i, level) in envelope.heights.enumerated() {
                        let h = max(1.5, size.height * level)
                        let rect = CGRect(x: CGFloat(i) * step, y: (size.height - h) / 2,
                                          width: step * 0.68, height: h)
                        path.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.5, height: 1.5))
                    }
                    context.fill(path, with: .color(color))
                }.frame(height: 40)
                HStack(spacing: 4) {
                    Image(systemName: release ? "arrow.up" : "arrow.down")
                    Text(label)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(highlight ? color : Palette.quiet(scheme))
                .padding(.horizontal, 8)
                .background {
                    if highlight {
                        Capsule().fill(color.opacity(0.14)).padding(.vertical, -2)
                    }
                }
            }
        }
    }
}
