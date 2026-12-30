import SwiftUI

struct Panel: View {
    static let initialSize = CGSize(width: 940, height: 680)
    static let minimumSize = CGSize(width: 700, height: 530)

    @ObservedObject var studio: Studio
    var version: String? = Bundle.main.bundleIdentifier == "local.taplab.studio"
        ? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String : nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var info = false
    private var tint: Color { studio.tone.tint(scheme) }
    private var silent: Bool { studio.muted || studio.level == 0 }

    var body: some View {
        GeometryReader { space in
            let width = min(space.size.width, 1180)
            let compact = width < 850
            let margin: CGFloat = compact ? 20 : 32
            let inner = width - 2 * margin
            let keyHeight = min(60, max(44, (space.size.height - 445) / 5))
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if studio.failed || [.permission, .unavailable].contains(studio.globalState) {
                        assistance.padding(.top, 10)
                    }
                    SwitchPreview(tone: studio.tone, mode: studio.mode, compact: compact,
                                  pressed: !studio.keys.isEmpty)
                        .padding(.vertical, 17)
                    switchStrip(compact: compact)
                    typing.padding(.top, 18)
                    Keyboard(studio: studio, keys: studio.keys, width: inner, keyHeight: keyHeight)
                        .id(studio.tone)
                        .padding(.top, 12)
                    controls(width: inner, compact: compact).padding(.top, 22)
                }
                .frame(width: inner)
                .padding(.horizontal, margin)
                .padding(.top, 8)
                .padding(.bottom, 23)
                .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: .center)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(minWidth: Self.minimumSize.width, idealWidth: Self.initialSize.width,
               minHeight: Self.minimumSize.height, idealHeight: Self.initialSize.height)
        .background(Color(nsColor: Palette.canvas))
        .foregroundStyle(Palette.ink(scheme))
        .tint(tint)
        .alert("Couldn’t Switch Sounds", isPresented: Binding(
            get: { studio.toneError != nil },
            set: { if !$0 { studio.toneError = nil } }
        )) { Button("OK") { studio.toneError = nil } }
        message: { Text(studio.toneError ?? "") }
    }

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text("TapLab").font(.system(size: 21, weight: .bold, design: .rounded))
            }
            Spacer(minLength: 12)
            Toggle(isOn: Binding(
                get: { studio.globalState != .off },
                set: { studio.enableGlobal($0) }
            )) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Background Sound").font(.system(size: 13, weight: .medium))
                    if studio.globalState != .off {
                        Text(studio.globalState.label)
                            .font(.system(size: 11)).foregroundStyle(Palette.quiet(scheme))
                    }
                }
            }
            .toggleStyle(.switch)
            .fixedSize()
            .help("Play sounds in other apps using Input Monitoring. TapLab doesn’t save keystrokes.")
            Divider().frame(height: 20).padding(.horizontal, 3)
            Button {
                studio.toggleMute()
                studio.focus()
            } label: {
                Image(systemName: silent ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 32, height: 32)
            }
            .help(silent ? "Unmute" : "Mute")
            .accessibilityLabel(silent ? "Unmute" : "Mute")
            Button { info = true } label: {
                Image(systemName: "info.circle").frame(width: 32, height: 32)
            }
            .help("How to play and sound credits")
            .accessibilityLabel("How to Play and Credits")
            .popover(isPresented: $info, arrowEdge: .bottom) {
                Guide(version: version)
            }
            .onChange(of: info) { if !info { studio.focus() } }
        }
        .font(.system(size: 17, weight: .medium))
        .buttonStyle(.borderless)
        .frame(minHeight: 34)
    }

    private func switchStrip(compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 10) {
            ForEach(Tone.allCases, id: \.self) { tone in
                Button(tone.title) { studio.select(tone) }
                    .buttonStyle(SwitchButtonStyle(tone: tone, selected: studio.tone == tone, compact: compact))
                    .accessibilityLabel(tone == .magnetic ? "Simulated Magnetic Switch" : tone.title + " Switch")
                    .accessibilityAddTraits(studio.tone == tone ? .isSelected : [])
                    .help("Preview " + tone.title + ". " + tone.character)
            }
        }.accessibilityElement(children: .contain).accessibilityLabel("Switch Sound")
    }

    private var typing: some View {
        HStack(spacing: 10) {
            Image(systemName: "pencil.line").font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint).accessibilityHidden(true)
            ZStack(alignment: .leading) {
                if studio.empty {
                    Text("Type here or click a key to listen.")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.quiet(scheme)).padding(.leading, 5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                Editor(studio: studio).frame(height: 34)
            }
            if !studio.empty {
                Button { studio.clear() } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear Text").help("Clear Text")
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 50)
        .background(scheme == .dark ? Color(hex: 0x252A34) : Color.white,
                    in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(
            contrast == .increased ? Color.primary : tint.opacity(0.32)))
        .contentShape(Rectangle()).onTapGesture { studio.focus() }
    }

    private func controls(width: CGFloat, compact: Bool) -> some View {
        HStack(alignment: .top, spacing: compact ? 18 : 32) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Playback").font(.headline)
                Picker("Playback", selection: $studio.mode) {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented).controlSize(.large)
                .accessibilityLabel("Playback Mode")
                Text(studio.mode.detail)
                    .font(.system(size: 12)).foregroundStyle(Palette.quiet(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: max(302, width * 0.43), alignment: .leading)
            Divider().frame(height: 56)
            volumeControl("Volume", $studio.level, primary: true)
            volumeControl("Release", $studio.rebound, primary: false)
        }
    }

    private func volumeControl(_ label: String, _ value: Binding<Double>, primary: Bool) -> some View {
        let enabled = primary || studio.mode == .bounce
        return VStack(spacing: 7) {
            HStack {
                Text(label).font(.headline)
                Spacer(minLength: 4)
                Text(enabled ? value.wrappedValue.formatted(.percent.precision(.fractionLength(0))) : "Off")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(Palette.quiet(scheme))
            }
            Slider(value: value, in: 0...1, onEditingChanged: { dragging in
                if primary && dragging { studio.muted = false }
                if !dragging { studio.focus() }
            })
            .frame(minHeight: 28)
            .accessibilityLabel(primary ? "Volume" : "Release Volume")
            .help(primary ? "Adjust all keyboard sounds" : "Adjust the sound when you lift a key in Press & Release")
            .disabled(!enabled)
        }
    }

    private var assistance: some View {
        VStack(alignment: .leading, spacing: 8) {
            if studio.globalState == .permission {
                Text("To hear keys in other apps, allow TapLab in Input Monitoring. TapLab doesn’t save keystrokes.")
                HStack {
                    Button("Open Input Monitoring…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }.help("Find this copy of TapLab to add it to Input Monitoring.")
                    retry
                }
            } else if studio.globalState == .unavailable {
                HStack { Text("Try again or reopen TapLab to restore background sound."); retry }
            }
            if studio.failed {
                HStack {
                    Text("Check your audio output, then try again.")
                    Button("Retry Audio") { studio.audio.start(); studio.focus() }
                }
            }
        }
        .font(.body)
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var retry: some View {
        Button("Try Again") { studio.global.refresh(ask: true) }
            .help("Check Input Monitoring access again. Restart TapLab if macOS asks you to.")
    }
}

private struct Guide: View {
    let version: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Explore TapLab").font(.title2.bold())
                Spacer()
                if let version { Text("v" + version).foregroundStyle(.secondary) }
            }
            Text("Type a word with Blue, then try it with Silent. Listen for the difference in each click.")
            Text("Choose Press & Release. Hold Space, then lift your finger. Use Release to soften the second sound.")
            Divider()
            Text("Background Sound").font(.headline)
            Text("Input Monitoring lets TapLab play sounds in other apps. TapLab doesn’t save keystrokes. Text in the typing area disappears when you quit.")
            Divider()
            Text("Sound Credits").font(.headline)
            Text("Recordings of real keyboards capture the small differences between switches. Magnetic is simulated from Red.")
            Text("CC0 recordings on Freesound by UberBosser, handygaber, majod, ujonathan and bonesawmgraw.")
                .foregroundStyle(.secondary)
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20).frame(width: 365)
    }
}
