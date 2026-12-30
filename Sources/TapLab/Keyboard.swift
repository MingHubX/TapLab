import SwiftUI

private struct Cap: Identifiable {
    let id: UInt16
    let text: String
    var units: Double
    init(_ code: UInt16, _ text: String, _ units: Double = 1) {
        id = code
        self.text = text
        self.units = units
    }
    var accent: Bool { [49, 53, 36].contains(id) }
    var modifier: Bool { (units > 1 && id != 42) || id >= 123 || id == 63 || id == 59 }
    var spokenName: String {
        switch id {
        case 49: "Space"
        case 51: "Delete"
        case 53: "Escape"
        case 54: "Right Command"
        case 55: "Left Command"
        case 56: "Left Shift"
        case 60: "Right Shift"
        case 58: "Left Option"
        case 61: "Right Option"
        case 59: "Control"
        case 123: "Left Arrow"
        case 124: "Right Arrow"
        case 125: "Down Arrow"
        case 126: "Up Arrow"
        case 36: "Return"
        default: text
        }
    }

    static let rows: [[Cap]] = [
        [Cap(53,"esc"),Cap(18,"1"),Cap(19,"2"),Cap(20,"3"),Cap(21,"4"),Cap(23,"5"),
         Cap(22,"6"),Cap(26,"7"),Cap(28,"8"),Cap(25,"9"),Cap(29,"0"),Cap(27,"-"),Cap(24,"="),Cap(51,"⌫",2)],
        [Cap(48,"tab",1.5),Cap(12,"Q"),Cap(13,"W"),Cap(14,"E"),Cap(15,"R"),Cap(17,"T"),
         Cap(16,"Y"),Cap(32,"U"),Cap(34,"I"),Cap(31,"O"),Cap(35,"P"),Cap(33,"["),Cap(30,"]"),Cap(42,"\\",1.5)],
        [Cap(57,"caps lock",1.75),Cap(0,"A"),Cap(1,"S"),Cap(2,"D"),Cap(3,"F"),Cap(5,"G"),Cap(4,"H"),
         Cap(38,"J"),Cap(40,"K"),Cap(37,"L"),Cap(41,";"),Cap(39,"'"),Cap(36,"return  ↵",2.25)],
        [Cap(56,"⇧  shift",2.25),Cap(6,"Z"),Cap(7,"X"),Cap(8,"C"),Cap(9,"V"),Cap(11,"B"),Cap(45,"N"),
         Cap(46,"M"),Cap(43,","),Cap(47,"."),Cap(44,"/"),Cap(60,"shift  ⇧",2.75)],
        [Cap(63,"fn"),Cap(59,"⌃"),Cap(58,"⌥",1.25),Cap(55,"⌘",1.25),Cap(49,"space",5),
         Cap(54,"⌘",1.25),Cap(61,"⌥",1.25),Cap(123,"←"),Cap(126,"↑"),Cap(124,"→")]
    ]
}

private struct Keycap: View {
    let cap: Cap
    let active: Bool
    let width: CGFloat
    let height: CGFloat
    let studio: Studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovered = false
    @State private var held = false

    var body: some View {
        let short = height < 34
        let dark = scheme == .dark
        let tinted = cap.accent || active
        let accent = studio.tone.tint(scheme)
        let face = cap.modifier
            ? Color(hex: dark ? 0x303541 : 0xE3E8F0)
            : Color(hex: dark ? 0x414754 : 0xFCFDFF)
        let label = tinted ? (dark ? Color(hex: 0x181B22) : .white) : Palette.ink(scheme)
        let depth: CGFloat = short ? 2 : 3.5
        let shape = RoundedRectangle(cornerRadius: short ? 5 : 8, style: .continuous)
        ZStack(alignment: .bottom) {
            shape.fill(tinted ? accent : Color(hex: dark ? 0x252932 : 0xBBC5D1))
                .brightness(tinted ? -0.19 : 0)
                .shadow(color: .black.opacity(active ? 0.06 : 0.21), radius: 1.1, y: 1.2)
            shape.fill(tinted ? accent : face)
                .overlay {
                    shape.fill(LinearGradient(colors: [.white.opacity(dark ? 0.06 : 0.07), .clear, .black.opacity(0.04)],
                                              startPoint: .top, endPoint: .bottom))
                }
                .overlay {
                    if cap.id == 49 {
                        Image(systemName: "waveform").font(.system(size: 19, weight: .semibold))
                    } else {
                        Text(cap.text)
                            .font(.system(size: short ? 13 : cap.text.count > 1 ? 12 : 16,
                                          weight: .medium, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .foregroundStyle(label)
                .overlay(shape.strokeBorder(contrast == .increased ? label : .white.opacity(dark ? 0.12 : 0.5)))
                .overlay(shape.strokeBorder(hovered && !active ? (tinted ? label : accent) : .clear, lineWidth: 1.5))
                .frame(height: height - depth)
                .offset(y: active ? 0 : -depth)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !held else { return }
                held = true
                studio.focus()
                studio.hit(cap.id, down: true, virtual: true)
            }
            .onEnded { _ in
                held = false
                studio.hit(cap.id, down: false, virtual: true)
            })
        .onChange(of: active) { if !active { held = false } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Play " + cap.spokenName)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            studio.hit(cap.id, down: true, virtual: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                studio.hit(cap.id, down: false, virtual: true)
            }
        }
    }
}

struct Keyboard: View {
    let studio: Studio
    let keys: Set<UInt16>
    let width: CGFloat
    let keyHeight: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let gap: CGFloat = width < 735 ? 4 : 6
        let inset: CGFloat = 14
        let pitch = (width - 2 * inset + gap) / 15
        let dark = scheme == .dark
        VStack(spacing: gap) {
            ForEach(0..<Cap.rows.count, id: \.self) { index in
                HStack(spacing: gap) {
                    ForEach(Cap.rows[index]) { cap in
                        let keyWidth = pitch * cap.units - gap
                        if cap.id == 126 {
                            VStack(spacing: 4) {
                                Keycap(cap: cap, active: keys.contains(126), width: keyWidth,
                                       height: (keyHeight - 4)/2, studio: studio)
                                Keycap(cap: Cap(125,"↓"), active: keys.contains(125), width: keyWidth,
                                       height: (keyHeight - 4)/2, studio: studio)
                            }
                        } else {
                            Keycap(cap: cap, active: keys.contains(cap.id), width: keyWidth,
                                   height: keyHeight, studio: studio)
                        }
                    }
                }
            }
        }
        .padding(inset)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            shape.fill(Color(hex: dark ? 0x101217 : 0xA3AEBD)).offset(y: 4)
                .shadow(color: Color.black.opacity(dark ? 0.32 : 0.14), radius: 9, y: 5)
            shape.fill(LinearGradient(colors: [Color(hex: dark ? 0x2A303B : 0xDBE2EC),
                                               Color(hex: dark ? 0x1E232C : 0xC7D0DE)],
                                      startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(.white.opacity(dark ? 0.12 : 0.66)))
                .overlay(shape.stroke(.black.opacity(0.09), lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keyboard")
    }
}
