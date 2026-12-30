import AVFoundation

enum Tone: String, CaseIterable {
    case blue, red, brown, black, silent, magnetic

    var title: String {
        switch self {
        case .blue: "Blue"
        case .red: "Red"
        case .brown: "Brown"
        case .black: "Black"
        case .silent: "Silent"
        case .magnetic: "Magnetic"
        }
    }

    func file(_ sample: Sample) -> String {
        self == .blue ? sample.name : rawValue + "-" + sample.name
    }
}

enum SoundBank {
    enum LoadFailure: Error { case missing(String), invalid(String) }
    static func load(_ tone: Tone = .blue) throws -> [Sample: AVAudioPCMBuffer] {
        var bank: [Sample: AVAudioPCMBuffer] = [:]
        #if SWIFT_PACKAGE
        let resources: Bundle = Bundle.main.bundleIdentifier == "local.taplab.studio" ? .main : .module
        #else
        let resources = Bundle.main
        #endif
        for sample in Sample.all {
            guard let url = resources.url(forResource: tone.file(sample), withExtension: "wav")
            else { throw LoadFailure.missing(tone.file(sample)) }
            let file = try AVAudioFile(forReading: url)
            guard file.processingFormat.channelCount == 1, file.processingFormat.sampleRate == 48000,
                  file.length > 0, file.length < 48000,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length))
            else { throw LoadFailure.invalid(tone.file(sample)) }
            try file.read(into: buffer)
            bank[sample] = buffer
        }
        return bank
    }
}

@MainActor
final class AudioRack {
    private let engine: AVAudioEngine
    private var active = false

    init(engine: AVAudioEngine = AVAudioEngine()) {
        self.engine = engine
    }

    private var bank: [Sample: AVAudioPCMBuffer] = [:]
    private var cache: [Tone: [Sample: AVAudioPCMBuffer]] = [:]
    private(set) var tone: Tone = .blue

    // Commit a change only after the entire bank has loaded successfully.
    func select(_ choice: Tone) throws {
        let clips = try cache[choice] ?? SoundBank.load(choice)
        if choice != tone { stopVoices() }
        cache[choice] = clips
        bank = clips
        tone = choice
    }

    private var voices: [AVAudioPlayerNode] = []
    private var cursor = 0
    private var observer: NSObjectProtocol?
    var onFailure: ((Bool) -> Void)?
    var volume: Float = 0.65 {
        didSet {
            engine.mainMixerNode.outputVolume = volume * 0.72
            if volume == 0 && oldValue > 0 { stopVoices() }
        }
    }

    func start() {
        active = true
        do {
            if bank.isEmpty { try select(tone) }
            if voices.isEmpty {
                let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)
                for _ in 0..<24 {
                    let voice = AVAudioPlayerNode()
                    engine.attach(voice)
                    engine.connect(voice, to: engine.mainMixerNode, format: format)
                    voices.append(voice)
                }
                observer = NotificationCenter.default.addObserver(
                    forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in if self?.active == true { self?.start() } }
                }
            }
            if !engine.isRunning {
                guard engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 else {
                    onFailure?(true)
                    return
                }
                engine.mainMixerNode.outputVolume = volume * 0.72
                engine.prepare()
                try engine.start()
            }
            onFailure?(false)
        } catch {
            onFailure?(true)
        }
    }

    func play(_ sample: Sample, gain: Float) {
        guard gain > 0, volume > 0, engine.isRunning, let clip = bank[sample] else { return }
        let voice = voices[cursor]
        cursor = (cursor + 1) % voices.count
        // A nil timestamp on a running player defers the attack. Give each hit
        // its own sample-zero start, even when reusing a voice from the pool.
        if voice.isPlaying { voice.stop() }
        voice.volume = gain
        voice.scheduleBuffer(clip, completionHandler: nil)
        voice.play()
    }

    // Changing mixer volume or replacing the bank leaves scheduled buffers intact.
    private func stopVoices() {
        for voice in voices { voice.stop() }
    }

    func pause() {
        active = false
        stopVoices()
        engine.pause()
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }
}
