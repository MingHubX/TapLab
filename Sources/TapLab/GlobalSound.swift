import AppKit
import Carbon
import IOKit.hidsystem

enum GlobalState: Equatable {
    case off, permission, unavailable, playing, muted, secure

    var label: String {
        switch self {
        case .off: "Only in TapLab"
        case .permission: "Input Monitoring required"
        case .unavailable: "Can’t detect keys. Try again."
        case .playing: "Active in other apps"
        case .muted: "Muted"
        case .secure: "Paused during secure input"
        }
    }
}

struct KeyAction {
    let code: UInt16
    let down: Bool

    // Convert only the physical controls needed for sound. Never extract text.
    init?(type: CGEventType, code: UInt16, flags: CGEventFlags,
          repeated: Bool, held: Bool) {
        self.code = code
        switch type {
        case .keyDown:
            guard !repeated, flags.intersection([.maskCommand, .maskControl]).isEmpty else { return nil }
            down = true
        case .keyUp:
            down = false
        case .flagsChanged:
            func sideDown(_ group: CGEventFlags, _ side: Int32, _ otherSide: Int32) -> Bool {
                let heldSides = flags.rawValue & UInt64(side | otherSide)
                // Some keyboards report only the group flag, even when both sides are held.
                if heldSides == 0 { return flags.contains(group) && !held }
                return heldSides & UInt64(side) != 0
            }

            switch Int(code) {
            case kVK_Shift: down = sideDown(.maskShift, NX_DEVICELSHIFTKEYMASK, NX_DEVICERSHIFTKEYMASK)
            case kVK_RightShift: down = sideDown(.maskShift, NX_DEVICERSHIFTKEYMASK, NX_DEVICELSHIFTKEYMASK)
            case kVK_Option: down = sideDown(.maskAlternate, NX_DEVICELALTKEYMASK, NX_DEVICERALTKEYMASK)
            case kVK_RightOption: down = sideDown(.maskAlternate, NX_DEVICERALTKEYMASK, NX_DEVICELALTKEYMASK)
            case kVK_Control: down = sideDown(.maskControl, NX_DEVICELCTLKEYMASK, NX_DEVICERCTLKEYMASK)
            case kVK_RightControl: down = sideDown(.maskControl, NX_DEVICERCTLKEYMASK, NX_DEVICELCTLKEYMASK)
            case kVK_Command: down = sideDown(.maskCommand, NX_DEVICELCMDKEYMASK, NX_DEVICERCMDKEYMASK)
            case kVK_RightCommand: down = sideDown(.maskCommand, NX_DEVICERCMDKEYMASK, NX_DEVICELCMDKEYMASK)
            default: return nil
            }
        default: return nil
        }
    }
}

@MainActor
protocol KeyboardSource: AnyObject {
    var authorized: Bool { get }
    var secure: Bool { get }
    var running: Bool { get }
    func request()
    func start(_ receive: @escaping (CGEventType, UInt16, CGEventFlags, Bool) -> Void) -> Bool
    func stop()
}

@MainActor
final class SessionKeys: KeyboardSource {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var receive: ((CGEventType, UInt16, CGEventFlags, Bool) -> Void)?
    var authorized: Bool { CGPreflightListenEventAccess() }
    var secure: Bool { IsSecureEventInputEnabled() }
    var running: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }
    func request() { _ = CGRequestListenEventAccess() }

    func start(_ receive: @escaping (CGEventType, UInt16, CGEventFlags, Bool) -> Void) -> Bool {
        stop()
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) {
            $0 | (CGEventMask(1) << $1.rawValue)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, context in
                // The source is installed exclusively on the main run loop.
                if let context {
                    MainActor.assumeIsolated {
                        let owner = Unmanaged<SessionKeys>.fromOpaque(context).takeUnretainedValue()
                        owner.deliver(type, event)
                    }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }
        self.port = tap
        self.source = source
        self.receive = receive
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return running
    }

    private func deliver(_ type: CGEventType, _ event: CGEvent) {
        // A disabled tap is rebuilt by the health check after rechecking permission.
        guard type == .keyDown || type == .keyUp || type == .flagsChanged,
              !secure else { return }
        let key = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let repeated = type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        receive?(type, key, event.flags, repeated)
    }

    func stop() {
        receive = nil
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        port = nil
    }
}

@MainActor
final class GlobalSound {
    private let source: KeyboardSource
    private var instrument = Instrument()
    private var timer: Timer?
    private(set) var state = GlobalState.off
    private(set) var requested = false
    var muted = false {
        didSet {
            guard muted != oldValue else { return }
            clear()
            refresh(notify: true)
        }
    }
    var mode: Mode = .bounce { didSet { instrument.mode = mode } }
    var onChange: (() -> Void)?
    var onSound: ((Sample) -> Void)?
    var foreground = false { didSet { if foreground != oldValue { clear() } } }

    init(source: KeyboardSource) { self.source = source }

    func enable(_ enabled: Bool, ask: Bool = false) {
        requested = enabled
        if !enabled {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            let check = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            check.tolerance = 0.4
            RunLoop.main.add(check, forMode: .common)
            timer = check
        }
        refresh(ask: ask)
    }

    func clear() { instrument.reset() }

    func refresh(ask: Bool = false, notify: Bool = false) {
        if ask && requested && !source.authorized { source.request() }
        let next: GlobalState
        if !requested { next = .off }
        else if !source.authorized { next = .permission }
        else if muted { next = .muted }
        else if source.secure { next = .secure }
        else if source.running { next = .playing }
        else {
            clear()
            let ok = source.start { [weak self] type, code, flags, repeated in
                guard let self, self.state == .playing, !self.foreground, NSApp?.isActive != true else { return }
                guard let key = KeyAction(type: type, code: code, flags: flags, repeated: repeated,
                                          held: self.instrument.isHeld(code)) else { return }
                if let sample = self.instrument.handle(Stroke(code: code), down: key.down) {
                    self.onSound?(sample)
                }
            }
            next = ok ? .playing : .unavailable
        }
        if next != .playing && (state == .playing || next == .unavailable) {
            source.stop()
            clear()
        }
        let changed = state != next
        state = next
        if changed || notify { onChange?() }
    }
}
