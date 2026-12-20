import SwiftUI
import AppKit

@MainActor
final class Studio: ObservableObject {
    let audio: AudioRack
    private let defaults: UserDefaults
    private var preview: Task<Void, Never>?
    @Published private(set) var tone = Tone.blue
    @Published var toneError: String?
    let global: GlobalSound
    @Published private(set) var globalState = GlobalState.off
    var statusChanged: (() -> Void)?
    private static let globalKey = "playInOtherApps"

    private var instrument = Instrument()
    weak var editor: NSTextView?
    @Published var mode: Mode = .bounce {
        didSet {
            cancelPreview()
            instrument.mode = mode
            global.mode = mode
            keys = []
            defaults.set(mode.rawValue, forKey: "mode")
            focus()
        }
    }
    @Published var keys = Set<UInt16>()
    @Published var empty = true
    @Published var failed = false
    @Published var muted = false {
        didSet { defaults.set(muted, forKey: "muted"); updateLevel() }
    }
    @Published var level = 0.65 {
        didSet { defaults.set(level, forKey: "level"); updateLevel() }
    }
    @Published var rebound = 0.50 {
        didSet { defaults.set(rebound, forKey: "rebound") }
    }

    init(defaults: UserDefaults = .standard, rack: AudioRack? = nil, source: KeyboardSource? = nil) {
        self.global = GlobalSound(source: source ?? SessionKeys())
        self.defaults = defaults
        self.audio = rack ?? AudioRack()
        audio.onFailure = { [weak self] value in self?.failed = value }
        global.onSound = { [weak self] sample in
            self?.cancelPreview()
            self?.play(sample)
        }
        global.onChange = { [weak self] in
            guard let self else { return }
            self.globalState = self.global.state
            self.syncAudio()
            self.statusChanged?()
        }
    }

    func restore() {
        func volume(_ key: String, fallback: Double) -> Double {
            guard let v = defaults.object(forKey: key) as? Double, (0...1).contains(v) else { return fallback }
            return v
        }
        // Discard obsolete preferences from earlier builds.
        defaults.removeObject(forKey: "dailyKeyPresses")
        defaults.removeObject(forKey: "countInOtherApps")
        level = volume("level", fallback: 0.65)
        rebound = volume("rebound", fallback: 0.50)
        muted = defaults.bool(forKey: "muted")
        if let raw = defaults.object(forKey: "mode") as? Int { mode = Mode(rawValue: raw) ?? .bounce }
        let saved = defaults.string(forKey: "tone") ?? ""
        select(Tone(rawValue: saved) ?? .blue, audition: false)
        // A restored preference must not re-request access after revocation.
        global.enable(defaults.bool(forKey: Self.globalKey))
    }

    func select(_ choice: Tone, audition: Bool = true) {
        cancelPreview()
        do {
            try audio.select(choice)
        } catch {
            toneError = "无法加载" + choice.title + "，请检查音效文件。"
            return
        }
        toneError = nil
        tone = choice
        defaults.set(choice.rawValue, forKey: "tone")
        reset()
        global.clear()
        statusChanged?()
        if global.foreground { focus() }
        guard audition, !muted, level > 0 else { return }
        play(Sample(space: false, release: false, index: 0))
        guard mode == .bounce else { return }
        preview = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.play(Sample(space: false, release: true, index: 0))
        }
    }

    private func cancelPreview() {
        preview?.cancel()
        preview = nil
    }

    func enableGlobal(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.globalKey)
        global.enable(enabled, ask: enabled)
        focus()
    }

    func setForeground(_ isKey: Bool) {
        global.foreground = isKey
        reset()
        global.refresh()
        syncAudio()
        if isKey { focus() }
    }

    private func syncAudio() {
        if global.foreground || globalState == .playing { audio.start() }
        else { audio.pause() }
    }

    private func play(_ sample: Sample) {
        audio.play(sample, gain: sample.release ? Float(rebound) : 1)
    }

    func toggleMute() {
        if level == 0 { level = 0.65; muted = false }
        else { muted.toggle() }
    }

    func focus() {
        if let editor { editor.window?.makeFirstResponder(editor) }
    }

    func clear() {
        editor?.unmarkText()
        editor?.string = ""
        editor?.undoManager?.removeAllActions()
        empty = true
        focus()
    }

    private func updateLevel() {
        let silent = muted || level == 0
        if global.muted != silent { reset() }
        audio.volume = muted ? 0 : Float(level)
        global.muted = silent
    }

    func reset() {
        cancelPreview()
        instrument.reset()
        keys = []
    }

    func modifierChanged(_ code: UInt16, flags: NSEvent.ModifierFlags) {
        guard let key = KeyAction(type: .flagsChanged, code: code,
                                  flags: CGEventFlags(rawValue: UInt64(flags.rawValue)),
                                  repeated: false, held: instrument.isHeld(code)) else { return }
        hit(key.code, down: key.down)
    }

    func hit(_ code: UInt16, down: Bool, virtual: Bool = false, repeated: Bool = false) {
        if down && !repeated { cancelPreview() }
        let sample = instrument.handle(Stroke(code: code, virtual: virtual), down: down, repeated: repeated)
        if let sample { play(sample) }
        if !repeated { keys = instrument.highlighted }
    }
}

@MainActor
final class StudioWindow: NSWindow {
    weak var studio: Studio?

    override func sendEvent(_ event: NSEvent) {
        if let studio, isKeyWindow, firstResponder === studio.editor {
            switch event.type {
            case .keyDown:
                if event.modifierFlags.intersection([.command, .control]).isEmpty {
                    studio.hit(event.keyCode, down: true, repeated: event.isARepeat)
                }
            case .keyUp:
                studio.hit(event.keyCode, down: false)
            case .flagsChanged:
                studio.modifierChanged(event.keyCode, flags: event.modifierFlags)
            default: break
            }
        }
        super.sendEvent(event)
    }
}

@main
@MainActor
final class TapLab: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let studio = Studio()
    private var window: StudioWindow!
    private var statusItem: NSStatusItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = TapLab()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenu()
        let content = NSHostingView(rootView: Panel(studio: studio).preferredColorScheme(.light))
        window = StudioWindow(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.studio = studio
        window.delegate = self
        window.title = "TapLab"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(Palette.base)
        window.contentView = content
        studio.statusChanged = { [weak self] in self?.refreshMenu() }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontChanged), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        studio.restore()
        studio.focus()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        studio.setForeground(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        studio.setForeground(false)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !studio.global.requested
    }

    func applicationWillTerminate(_ notification: Notification) {
        studio.global.enable(false)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        studio.global.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    @objc private func frontChanged() { studio.global.clear() }

    @objc private func showPanel() {
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        studio.focus()
    }

    @objc private func mute() { studio.toggleMute() }

    @objc private func disableGlobalSound() {
        showPanel()
        studio.enableGlobal(false)
    }

    @objc private func switchTone(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let tone = Tone(rawValue: raw) else { return }
        studio.select(tone)
        if studio.toneError != nil { showPanel() }
    }

    private func refreshMenu() {
        guard studio.global.requested else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        let title = "TapLab · " + studio.globalState.label
        let symbol = studio.globalState == .playing ? "waveform" : "keyboard"
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: title)
        item.button?.toolTip = title
        let menu = NSMenu()
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        let sounds = NSMenu()
        for tone in Tone.allCases {
            let entry = sounds.addItem(withTitle: tone.title, action: #selector(switchTone(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = tone.rawValue
            entry.state = studio.tone == tone ? .on : .off
        }
        let soundTitle = "键盘声音 · " + studio.tone.title
        sounds.title = soundTitle
        menu.addItem(withTitle: soundTitle, action: nil, keyEquivalent: "").submenu = sounds
        for (name, action) in [
            ("打开 TapLab", #selector(showPanel)),
            (studio.global.muted ? "取消静音" : "静音", #selector(mute)),
            ("关闭后台音效", #selector(disableGlobalSound))
        ] {
            menu.addItem(withTitle: name, action: action, keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 TapLab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
    }

    private func installMenu() {
        let main = NSMenu()
        let app = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        app.addItem(withTitle: "关于 TapLab", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏 TapLab", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "退出 TapLab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "编辑")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (title, action, shortcut) in [("撤销","undo:","z"), ("重做","redo:","Z"), ("剪切","cut:","x"),
                                         ("拷贝","copy:","c"), ("粘贴","paste:","v"), ("全选","selectAll:","a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: shortcut)
        }
        let windows = NSMenu(title: "窗口")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = windows
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
    }
}

struct Editor: NSViewRepresentable {
    let studio: Studio
    class Delegate: NSObject, NSTextViewDelegate {
        let studio: Studio
        init(_ studio: Studio) { self.studio = studio }
        @MainActor func textDidChange(_ notification: Notification) {
            studio.empty = studio.editor?.string.isEmpty ?? true
        }
        @MainActor func textDidEndEditing(_ notification: Notification) { studio.reset() }
    }
    func makeCoordinator() -> Delegate { Delegate(studio) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        scroll.hasVerticalScroller = false
        scroll.drawsBackground = false
        view.drawsBackground = false
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.allowsUndo = true
        view.font = .systemFont(ofSize: 18, weight: .medium)
        view.textColor = NSColor(Palette.ink)
        view.insertionPointColor = NSColor(Palette.blue)
        view.textContainerInset = NSSize(width: 0, height: 5)
        view.delegate = context.coordinator
        view.setAccessibilityLabel("打字试听区")
        studio.editor = view
        return scroll
    }
    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}
