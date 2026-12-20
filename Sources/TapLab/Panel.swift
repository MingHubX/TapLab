import SwiftUI

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

enum Palette {
    static let blue = Color(hex: 0x315FED)
    static let base = Color(hex: 0xF4F6FA)
    static let ink = Color(hex: 0x1B253B)
    static let quiet = Color(hex: 0x66738B)
    static let line = Color(hex: 0xDDE3EE)
}

extension Tone {
    var accent: Color {
        switch self {
        case .blue: Palette.blue
        case .red: Color(hex: 0xCD394B)
        case .brown: Color(hex: 0x995B30)
        case .black: Color(hex: 0x303847)
        case .silent: Color(hex: 0x13796D)
        case .magnetic: Color(hex: 0x7743CB)
        }
    }
}

struct Panel: View {
    @ObservedObject var studio: Studio
    var version: String? = Bundle.main.bundleIdentifier == "local.taplab.studio"
        ? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String : nil
    @State private var info = false
    var body: some View {
        VStack(spacing: 0) {
            header.padding(.bottom, 19)
            typing.padding(.bottom, 18)
            Keyboard(studio: studio, keys: studio.keys).id(studio.tone)
            HStack(spacing: 12) {
                ForEach(Mode.allCases, id: \.self) { mode in
                    choice(mode)
                }
            }
            .padding(.top, 29)
            HStack(spacing: 22) {
                control("主音量", "speaker.wave.2.fill", $studio.level, enabled: true)
                Rectangle().fill(Palette.line).frame(width: 1, height: 20)
                control("回弹音量", "arrow.uturn.up", $studio.rebound, enabled: studio.mode == .bounce)
            }
            .padding(.horizontal, 3)
            .padding(.top, 23)
            globalControl.padding(.top, 18)
        }
        .frame(width: 769)
        .padding(.horizontal, 34)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .background(Palette.base)
        .foregroundStyle(Palette.ink)
        .tint(Palette.blue)
        .alert("音色切换失败", isPresented: Binding(
            get: { studio.toneError != nil },
            set: { if !$0 { studio.toneError = nil } }
        )) { Button("好") { studio.toneError = nil } }
        message: { Text(studio.toneError ?? "") }
    }

    var toneStrip: some View {
        HStack(spacing: 2) {
            ForEach(Tone.allCases, id: \.self) { tone in
                let active = studio.tone == tone
                Button { studio.select(tone) } label: {
                    HStack(spacing: 6) {
                        Circle().fill(active ? Color.white : tone.accent).frame(width: 7, height: 7)
                        Text(tone.title).font(.system(size: 13, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? Color.white : Palette.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(active ? tone.accent : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .help("切换并试听" + tone.title)
            }
        }
        .padding(4)
        .background(.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line))
    }

    var header: some View {
        HStack(spacing: 11) {
            Image(systemName: "waveform").font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white).frame(width: 38, height: 38)
                .background(Palette.blue.gradient, in: RoundedRectangle(cornerRadius: 11))
                .shadow(color: Palette.blue.opacity(0.2), radius: 3, y: 2)
            Text("TapLab").font(.system(size: 26, weight: .bold, design: .rounded))
            if let version {
                Text("V" + version).font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.quiet).padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color(hex: 0xE7EBF3), in: RoundedRectangle(cornerRadius: 5))
            }
            Spacer()
            toneStrip
            Divider().frame(height: 15).padding(.horizontal, 4)
            Button {
                studio.toggleMute()
                studio.focus()
            } label: {
                Image(systemName: studio.muted || studio.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 27, height: 30)
            }
            .help("切换静音")
            Button { info.toggle() } label: {
                Image(systemName: "info.circle").frame(width: 24, height: 30)
            }
            .help("使用说明与音源")
            .popover(isPresented: $info, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("键盘声音 · " + studio.tone.title).font(.headline)
                    Text("连续敲几次同一个键，对比 A 和 B。切换到 C，按住空格再松开，听听回弹。屏幕键帽只试听，不输入文字。")
                    Text("开启后台音效并允许输入监控后，在其他应用打字也能听到键盘声。关闭窗口后可从菜单栏静音或退出。")
                    Text("点击上方音色即可切换并试听。磁轴模拟取自红轴录音，加入短暂的共鸣。其他新增音色由对应键盘录音剪辑，大键声做了额外调音。").font(.caption)
                    Text("CC0 · UberBosser、handygaber、majod、ujonathan、bonesawmgraw").font(.caption).foregroundStyle(Palette.quiet)
                }.fixedSize(horizontal: false, vertical: true).padding(18).frame(width: 292)
            }
            .onChange(of: info) { if !info { studio.focus() } }
        }
        .font(.system(size: 17, weight: .medium))
        .buttonStyle(.plain)
    }

    var globalControl: some View {
        HStack(spacing: 10) {
            Image(systemName: "macwindow.on.rectangle").frame(width: 20)
                .foregroundStyle(studio.globalState == .playing ? Palette.blue : Palette.quiet)
            Text(studio.globalState.label).font(.system(size: 13))
                .foregroundStyle(Palette.quiet)
            Spacer(minLength: 0)
            if studio.globalState == .permission {
                Button("输入监控设置") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                        NSWorkspace.shared.open(url)
                    }
                }.buttonStyle(.link)
                Button("定位应用") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }.buttonStyle(.link)
                 .help("在访达中找到当前 TapLab，将它添加到「输入监控」并允许访问。")
            }
            if studio.globalState == .unavailable || studio.globalState == .permission {
                Button("重新检测") { studio.global.refresh(ask: true) }
                    .help("授权后重新检测。若系统提示，请退出并重新打开 TapLab。")
            }
            if studio.failed {
                Button("重试音频") { studio.audio.start(); studio.focus() }
                    .buttonStyle(.link).foregroundStyle(.red)
            }
            Toggle("后台音效", isOn: Binding(
                get: { studio.globalState != .off },
                set: { studio.enableGlobal($0) }
            )).toggleStyle(.switch).fixedSize()
              .help("使用 macOS 输入监控权限在其他应用中播放键盘声，不记录文字")
        }
        .padding(.horizontal, 15).frame(height: 48)
        .background(.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line))
    }

    var typing: some View {
        HStack(spacing: 11) {
            Image(systemName: "text.cursor").font(.system(size: 17, weight: .medium))
                .foregroundStyle(Palette.blue).frame(width: 18)
            ZStack(alignment: .leading) {
                if studio.empty {
                    Text("在这里打字，或点按下方键帽试听…")
                        .font(.system(size: 16)).foregroundStyle(Palette.quiet).padding(.leading, 8)
                }
                Editor(studio: studio).frame(height: 34)
            }
            Button { studio.clear() } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Palette.quiet)
            }
            .buttonStyle(.plain).help("清空试听区").disabled(studio.empty).opacity(studio.empty ? 0 : 1)
        }
        .padding(.horizontal, 18)
        .frame(height: 60)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.line))
        .contentShape(Rectangle()).onTapGesture { studio.focus() }
    }

    func choice(_ mode: Mode) -> some View {
        let selected = studio.mode == mode
        return Button {
            studio.mode = mode
        } label: {
            HStack(spacing: 12) {
                Text(mode.letter).font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(selected ? .white : Palette.quiet)
                    .frame(width: 33, height: 33)
                    .background(selected ? Palette.blue : Palette.base, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 5) {
                    Text(mode.title).font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(selected ? Palette.blue : Palette.ink)
                    Text(mode.detail).font(.system(size: 12)).foregroundStyle(Palette.quiet)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(Palette.blue)
                }
            }
            .padding(.horizontal, 15)
            .frame(maxWidth: .infinity).frame(height: 78)
            .background(selected ? Color(hex: 0xEBF1FF) : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Palette.blue : Palette.line,
                                                                   lineWidth: selected ? 1.6 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    func control(_ label: String, _ icon: String, _ value: Binding<Double>, enabled: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 20).foregroundStyle(Palette.quiet)
            Text(label).fontWeight(.medium)
            Slider(value: value, in: 0...1, onEditingChanged: { dragging in
                if label == "主音量" && dragging { studio.muted = false }
                if !dragging { studio.focus() }
            }).accessibilityLabel(label)
            Text(enabled ? value.wrappedValue.formatted(.percent.precision(.fractionLength(0))) : "关闭")
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .frame(width: 42, alignment: .trailing)
        }.font(.system(size: 14)).disabled(!enabled).opacity(enabled ? 1 : 0.46)
    }
}
