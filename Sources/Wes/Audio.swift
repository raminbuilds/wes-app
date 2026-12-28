import SwiftUI
import AVFoundation
import Combine
import CoreAudio
import AudioToolbox
#if canImport(MusicCore)
import MusicCore
#endif

enum PracticeTuning {
    static var reference:Double {
        let value = UserDefaults.standard.double(forKey:"concertA")
        return (430...450).contains(value) ? value : 440
    }
}

struct InputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let uid: String?
    let name: String
    let channels: Int

    // A Core Audio device ID may change or be recycled after unplugging.
    func replacement(in available:[InputDevice], channel:Int) -> InputDevice? {
        guard let uid, !uid.isEmpty, channel >= 0 else { return nil }
        return available.first { $0.uid == uid && $0.channels > channel }
    }

    static func available() -> [InputDevice] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var config = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &config, 0, nil, &bytes) == noErr, bytes > 0 else { return nil }
            let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(bytes), alignment: MemoryLayout<AudioBufferList>.alignment)
            defer { raw.deallocate() }
            guard AudioObjectGetPropertyData(id, &config, 0, nil, &bytes, raw) == noErr else { return nil }
            let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
            let count = buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
            guard count > 0 else { return nil }
            var nameAddress = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let result = AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &nameSize, &name)
            let displayName = result == noErr ? (name?.takeRetainedValue() as String? ?? "Audio input") : "Audio input"
            nameAddress.mSelector = kAudioDevicePropertyDeviceUID
            var uid: Unmanaged<CFString>?
            let ok = AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &nameSize, &uid)
            return InputDevice(id: id, uid: ok == noErr ? uid?.takeRetainedValue() as String? : nil, name: displayName, channels: count)
        }.sorted { $0.name < $1.name }
    }

    static func defaultID() -> AudioDeviceID {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        _ = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return id
    }
}

@MainActor
final class GuitarInput: ObservableObject {
    @Published private(set) var devices: [InputDevice] = []
    @Published private(set) var deviceID: AudioDeviceID = 0
    @Published private(set) var channel = 0
    @Published private(set) var running = false
    @Published private(set) var pitch: Pitch?
    @Published private(set) var level: Double = -80
    @Published var message = ""
    @Published var tolerance = UserDefaults.standard.object(forKey:"pitchTolerance") as? Double ?? 25 {
        didSet { UserDefaults.standard.set(tolerance,forKey:"pitchTolerance") }
    }
    @Published var reference: Double = 440 { didSet { chordWorker.setReference(reference) } }
    @Published private(set) var sampleRate: Double = 0
    @Published private(set) var channelLevels: [Double] = []
    @Published private(set) var chordAnalysis: ChordAnalysis?
    let calibrationFrames = PassthroughSubject<(Double,[Double]),Never>()
    var onPracticeFrame: ((Double,[Double],Pitch?,[Int]?)->Void)?
    private let chordWorker = ChordWorker()
    func enableChordRecognition(_ enabled: Bool) {
        chordWorker.setEnabled(enabled)
        if !enabled { chordAnalysis = nil }
    }
    let ideaSink=IdeaSink()
    var beforeInputStops:(()->Void)?
    private var capture: HardwareCapture?
    private let analysis = DispatchQueue(label: "Wes.pitch", qos: .userInitiated)
    private var generation = UUID()
    private var history: [Double] = []
    private var received = false

    init() { refreshDevices() }
    var selectedDevice: InputDevice? { devices.first { $0.id == deviceID } }
    @Published private(set) var reconnecting = false
    private var liveDevice:InputDevice?
    private var monitor:Task<Void,Never>?
    private var lastLevel = 0.0
    private var retries = 0
    private func watch() {
        monitor?.cancel()
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds:1_000_000_000) } catch { return }
                guard let self, self.running || self.reconnecting else { return }
                self.refreshDevices()
            }
        }
    }
    func refreshDevices() {
        let available = InputDevice.available()
        if devices != available { devices = available }
        if let expected = liveDevice {
            let same = expected.replacement(in:devices,channel:channel)
            if running {
                let stalled = ProcessInfo.processInfo.systemUptime - lastLevel > 3
                if !stalled && devices.contains(expected) { return }
                stop()
                guard expected.uid?.isEmpty == false else { message = "Input disconnected. Choose the device again."; deviceID = 0; return }
                reconnecting = true
                liveDevice = expected
                deviceID = 0
                message = "Waiting for \(expected.name) · Input \(channel+1)."
                watch()
                return
            }
            guard reconnecting, let same else { return }
            if retries >= 3 { stop(); message = "Input could not recover. Select your device and start again."; return }
            retries += 1
            deviceID = same.id
            generation = UUID()
            openCapture(generation)
            return
        }
        if !devices.contains(where: { $0.id == deviceID && $0.channels > channel }) {
            let saved = UserDefaults.standard.string(forKey: "selectedAudioDevice")
            let savedID = UserDefaults.standard.string(forKey: "selectedAudioUID")
            let remembered = devices.first { savedID != nil ? $0.uid == savedID : $0.name == saved }
            let preferred = remembered ?? devices.first(where: { $0.name.localizedCaseInsensitiveContains("Scarlett") })
                ?? devices.first(where: { $0.id == InputDevice.defaultID() }) ?? devices.first
            deviceID = preferred?.id ?? 0
            let savedChannel = remembered != nil ? UserDefaults.standard.integer(forKey: "selectedAudioChannel") : 0
            channel = min(max(0, savedChannel), max(0, (preferred?.channels ?? 1)-1))
        }
    }
    func changeDevice(_ id: AudioDeviceID) {
        guard id != deviceID else { return }
        let resume = running
        stop()
        deviceID = id
        channel = 0
        saveSelection()
        message = ""
        if resume { start() }
    }
    func changeChannel(_ index: Int) {
        guard index != channel, let device = selectedDevice, index >= 0, index < device.channels else { return }
        let resume = running
        stop()
        channel = index
        saveSelection()
        message = ""
        if resume { start() }
    }
    private func saveSelection() {
        if let name = selectedDevice?.name {
            UserDefaults.standard.set(selectedDevice?.uid, forKey:"selectedAudioUID")
            UserDefaults.standard.set(name, forKey: "selectedAudioDevice")
            UserDefaults.standard.set(channel, forKey: "selectedAudioChannel")
        }
    }
    func start() {
        guard !running, !reconnecting else { return }
        retries = 0
        if selectedDevice == nil { refreshDevices() }
        message = ""
        let token = UUID()
        generation = token
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: openCapture(token)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    if granted { self.openCapture(token) }
                    else { self.message = "Microphone access was denied. Enable it in System Settings → Privacy & Security → Microphone." }
                }
            }
        default:
            message = "Enable microphone access in System Settings → Privacy & Security → Microphone."
        }
    }
    private func openCapture(_ token: UUID) {
        guard let device = selectedDevice, InputDevice.available().contains(device) else {
            message = "No input found. Connect your interface and refresh devices."; return
        }
        let queue = analysis
        let chordWorker = self.chordWorker
        do {
            let source = try HardwareCapture(device: device.id, channel: channel, onFrames: { [ideaSink] data,count in ideaSink.receive(data,count) },
                onLevels: { [weak self] levels in
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        self.lastLevel = ProcessInfo.processInfo.systemUptime
                        self.retries = 0
                        if self.message.hasPrefix("Input render error") { self.message = "" }
                        self.channelLevels = levels
                        if levels.indices.contains(self.channel) { self.level = levels[self.channel] }
                    }
                }, onError: { [weak self] status in
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        self.message = "Input render error \(status). Checking the connection…"
                    }
                }) { [weak self] samples, rate in
                let timestamp = ProcessInfo.processInfo.systemUptime
                queue.async {
                    let hop = min(samples.count,max(512,Int(rate*0.04)))
                    let step = hop/8
                    let envelope = (0..<8).map { index -> Double in
                        let start = samples.count-(8-index)*step
                        let sum = samples[start..<start+step].reduce(0.0){$0+Double($1)*Double($1)}
                        return 10*log10(max(1e-8,sum/Double(step)))
                    }
                    let recent = samples.suffix(1024)
                    let rms = sqrt(recent.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(1, recent.count)))
                    let db = max(-80, 20 * log10(max(rms, 0.00001)))
                    let frequency = db > -65 ? PitchDetector.detect(Array(samples.suffix(rate > 60000 ? 8192 : 4096)), sampleRate: rate) : nil
                    let chord = chordWorker.analyze(samples, rate: rate, audible: db > -60)
                    Task { @MainActor [weak self] in
                        guard let self, self.generation == token else { return }
                        self.receive(frequency, db: db, token: token)
                        if let result = chord { self.chordAnalysis = result.value }
                        self.calibrationFrames.send((timestamp,envelope))
                        self.onPracticeFrame?(timestamp,envelope,self.pitch,chord.map { $0.value?.notes ?? [] })
                    }
                }
            }
            try source.start()
            capture = source
            sampleRate = source.sampleRate
            received = false
            liveDevice = device
            reconnecting = false
            lastLevel = ProcessInfo.processInfo.systemUptime
            saveSelection()
            message = ""
            running = true
            watch()
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard let self, self.generation == token, self.running, !self.received else { return }
                self.message = "No audio frames received. Check the interface connection and macOS input permission, then restart input."
            }
        } catch {
            message = "Could not start \(device.name): \(error.localizedDescription)"
        }
    }
    private func receive(_ frequency: Double?, db: Double, token: UUID) {
        guard generation == token, running else { return }
        received = true
        guard let frequency else { history.removeAll(); pitch = nil; return }
        if let last = history.last, abs(log2(frequency / last)) > 0.08 { history.removeAll() }
        history.append(frequency)
        if history.count > 3 { history.removeFirst() }
        pitch = Music.pitch(history.sorted()[history.count / 2], reference: reference)
    }
    func stop() {
        monitor?.cancel()
        monitor = nil
        if reconnecting { message = "" }
        liveDevice = nil
        reconnecting = false
        beforeInputStops?()
        generation = UUID()
        capture?.stop()
        capture = nil
        running = false
        pitch = nil
        level = -80
        sampleRate = 0
        channelLevels = []
        chordAnalysis = nil
        history.removeAll()
    }
}

@MainActor
final class TonePlayer: ObservableObject {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    @Published var error: String?
    @Published private(set) var demonstrating = false
    private var demonstration = UUID()

    // Each note has an independent plucked-string envelope. Notes can be blocked or arpeggiated.
    func play(_ notes: [Int], arpeggiate: Bool = false, reference: Double = PracticeTuning.reference) {
        guard !notes.isEmpty else { return }
        do {
            if engine == nil {
                let e = AVAudioEngine()
                let p = AVAudioPlayerNode()
                let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
                e.attach(p)
                e.connect(p, to: e.mainMixerNode, format: format)
                try e.start()
                engine = e
                player = p
            }
            guard let player else { return }
            player.stop()
            let rate = 44100.0
            let spacing = arpeggiate ? 0.32 : 0.0
            let duration = 1.15 + spacing * Double(notes.count - 1)
            let frames = AVAudioFrameCount(duration * rate)
            let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
                  let samples = buffer.floatChannelData?[0] else { return }
            buffer.frameLength = frames
            for i in 0..<Int(frames) {
                let t = Double(i) / rate
                var value = 0.0
                for (index, note) in notes.enumerated() {
                    let local = t - Double(index) * spacing
                    guard local >= 0, local < 1.15 else { continue }
                    let f = Music.frequency(note, reference: reference)
                    let phase = 2 * Double.pi * f * local
                    let attack = min(1, local / 0.008)
                    let release = min(1, (1.15 - local) / 0.07)
                    let tone = sin(phase) + 0.36 * sin(2*phase) * exp(-2*local)
                        + 0.17 * sin(3*phase) * exp(-3*local)
                    value += tone * attack * release * exp(-2.5*local)
                }
                samples[i] = Float(value * 0.65 / sqrt(Double(notes.count)))
            }
            let token = UUID()
            demonstration = token
            demonstrating = true
            player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                // Leave room for the input analysis window and speaker decay.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 260_000_000)
                    guard self?.demonstration == token else { return }
                    self?.demonstrating = false
                }
            }
            player.play()
            error = nil
        } catch { self.error = "Playback could not start: \(error.localizedDescription)" }
    }
    func stop() {
        demonstration = UUID()
        demonstrating = false
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }
}

// The lock protects the UI switch. Analysis itself runs on the serial audio worker.
private final class ChordWorker: @unchecked Sendable {
    private let lock = NSLock()
    private var enabled = false
    private var reference = 440.0
    private var tick = 0
    func setEnabled(_ value: Bool) { lock.lock(); enabled = value; lock.unlock() }
    func setReference(_ value: Double) { lock.lock(); reference = value; lock.unlock() }
    func analyze(_ samples: [Float], rate: Double, audible: Bool) -> (value: ChordAnalysis?, updated: Bool)? {
        lock.lock(); let active = enabled; let reference = self.reference; lock.unlock()
        guard active else { return nil }
        tick += 1
        guard tick % 4 == 0 else { return nil }
        return (audible ? ChordDetector.detect(samples, sampleRate: rate, reference: reference) : nil, true)
    }
}
