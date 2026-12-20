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
    var short = false
    let studio: Studio
    @State private var hovered = false
    @State private var held = false

    var body: some View {
        let color = cap.accent || active
        let accent = studio.tone.accent
        let top = active ? accent.opacity(0.9) : cap.accent ? accent.opacity(0.78)
            : cap.modifier ? Color(hex: 0xE5EAF2) : Color.white
        let bottom = color ? accent
            : cap.modifier ? Color(hex: 0xCCD4E0) : Color(hex: 0xF0F3F8)
        let height: Double = short ? 20 : 44
        let shape = RoundedRectangle(cornerRadius: short ? 5 : 7, style: .continuous)
        ZStack(alignment: .bottom) {
            shape.fill(color ? accent : cap.modifier ? Color(hex: 0xA0ACBC) : Color(hex: 0xB7C1D0))
                .brightness(color ? -0.20 : 0)
                .shadow(color: .black.opacity(0.21), radius: 1.1, y: 1.6)
            shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                .background(.white, in: shape)
                .brightness(active ? -0.09 : 0)
                .overlay(shape.strokeBorder(.white.opacity(0.65)))
                .overlay {
                    if cap.id == 49 {
                        Image(systemName: "waveform").font(.system(size: 20, weight: .semibold))
                    } else {
                        Text(cap.text)
                            .font(.system(size: short ? 13 : cap.text.count > 1 ? 12 : 16,
                                          weight: .medium, design: .rounded))
                    }
                }
                .foregroundStyle(color ? .white : Palette.ink)
                .overlay(shape.strokeBorder(hovered ? accent.opacity(0.55) : .clear))
                .frame(height: height - (short ? 2 : 4))
                .offset(y: active ? 0 : (short ? -2 : -4))
        }
        .frame(width: cap.units * 50 - 5, height: height)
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
        .accessibilityLabel("试听 " + cap.text)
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
    var body: some View {
        VStack(spacing: 5) {
            ForEach(0..<Cap.rows.count, id: \.self) { index in
                HStack(spacing: 5) {
                    ForEach(Cap.rows[index]) { cap in
                        if cap.id == 126 {
                            VStack(spacing: 4) {
                                Keycap(cap: cap, active: keys.contains(126), short: true, studio: studio)
                                Keycap(cap: Cap(125,"↓"), active: keys.contains(125), short: true, studio: studio)
                            }
                        } else {
                            Keycap(cap: cap, active: keys.contains(cap.id), studio: studio)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            shape.fill(Color(hex: 0x98A4B6)).offset(y: 5)
                .shadow(color: Color(hex: 0x152344).opacity(0.17), radius: 10, y: 6)
            shape.fill(LinearGradient(colors: [Color(hex: 0xD1D8E3), Color(hex: 0xBAC5D5)],
                                      startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
                .overlay(shape.stroke(Color.black.opacity(0.09), lineWidth: 1))
        }
    }
}
