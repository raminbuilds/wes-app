import SwiftUI
import AVFoundation
import AudioToolbox
#if canImport(MusicCore)
import MusicCore
#endif

enum StudioError: LocalizedError {
    case bank, audio, library, diagnostic(String)
    var errorDescription: String? {
        switch self {
        case .bank: return "Wes couldn’t find its instrument bank. Open the complete Wes app."
        case .audio: return "Audio effects are unavailable. Check your sound output and reopen Wes."
        case .library: return "Choose a valid Standards.json library or a FretFoundry app that contains one."
        case .diagnostic(let reason): return reason
        }
    }
}

#if canImport(WesSampler)
import WesSampler
#endif

// The audio source owns a reference to the sample memory until the graph is gone.
private final class SampleState: @unchecked Sendable {
    let pointer: OpaquePointer
    init(_ bank: URL) throws {
        guard let p = ws_create(bank.path) else { throw StudioError.bank }
        pointer = p
    }
    deinit { ws_free(pointer) }
}

// The audio thread owns the clock. Both playback and offline diagnostics run the
// same renderer, with separate voice pools and a single shared bank of samples.
final class BandRig: @unchecked Sendable {
    let engine = AVAudioEngine()
    private let bus = AVAudioMixerNode()
    private let room = AVAudioUnitReverb()
    private let state: SampleState
    private var patchIDs = [Int](repeating:-1,count:BandPart.allCases.count)
    var position: Double { ws_position(state.pointer) }

    init(mix: Mix, offline: Bool = false) throws {
        guard let url = Bundle.main.url(forResource: "GeneralUser-GS", withExtension: "sf2") ??
                (FileManager.default.fileExists(atPath:"Resources/GeneralUser-GS.sf2") ? URL(fileURLWithPath:"Resources/GeneralUser-GS.sf2") : nil)
            else { throw StudioError.bank }
        state = try SampleState(url)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        if offline { try engine.enableManualRenderingMode(.offline,format: format,maximumFrameCount: 1024) }
        let source = AVAudioSourceNode(format:format) { [state] _,_,frames,list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            guard b.count == 2,let l = b[0].mData,let r = b[1].mData else { return kAudio_ParamError }
            ws_render(state.pointer,l.assumingMemoryBound(to:Float.self),r.assumingMemoryBound(to:Float.self),Int32(frames))
            return noErr
        }
        engine.attach(source); engine.attach(bus); engine.attach(room)
        room.loadFactoryPreset(.mediumRoom)
        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(componentType:kAudioUnitType_Effect,
                componentSubType:kAudioUnitSubType_PeakLimiter, componentManufacturer:kAudioUnitManufacturer_Apple,
                componentFlags:0, componentFlagsMask:0))
        engine.attach(limiter)
        engine.connect(source,to:bus,format:format)
        engine.connect(bus,to:room,format:format)
        engine.connect(room,to:limiter,format:format)
        engine.connect(limiter,to:engine.mainMixerNode,format:format)
        for part in BandPart.allCases { try load(part,patch:mix.strips[part.id].patch) }
        guard ws_patch(state.pointer,5,128,0) != 0 else { throw StudioError.bank }
        ws_gain(state.pointer,5,0.75,0)
        apply(mix)
        engine.prepare()
    }
    static func checkAudio() throws {
        var desc = AudioComponentDescription(componentType:kAudioUnitType_Effect, componentSubType:kAudioUnitSubType_PeakLimiter,
            componentManufacturer:kAudioUnitManufacturer_Apple,componentFlags:0,componentFlagsMask:0)
        guard AudioComponentFindNext(nil,&desc) != nil else { throw StudioError.audio }
    }
    func load(_ part: BandPart, patch: Int) throws {
        guard patchIDs[part.id] != patch else { return }
        let program = part.patches[patch].program
        guard ws_patch(state.pointer,Int32(part.id),part == .drums ? 128 : 0,Int32(program)) != 0 else { throw StudioError.bank }
        patchIDs[part.id] = patch
    }
    func apply(_ mix: Mix) {
        let trims: [[Float]] = [[1,1,0.90],[0.92,1],[1,1,1],[1.75,2.1,1.08,1.62,1.9,2.1,1.7,1.6],[1.15,1.18,1.03,1.0]]
        for part in BandPart.allCases {
            let gain = mix.gain(part)*trims[part.id][patchIDs[part.id]]
            ws_gain(state.pointer,Int32(part.id),gain,part.pan)
        }
        bus.outputVolume = Float(mix.master)
        room.wetDryMix = Float(mix.room*35)
    }
    func setRepeat(_ repeatSection: Bool) { ws_repeat(state.pointer,repeatSection ? 1 : 0) }
    func setBPM(_ bpm: Int) { ws_tempo(state.pointer,Int32(bpm)) }
    func setReference(_ hz:Double) { ws_reference(state.pointer, hz) }
    func start(_ arrangement: BandArrangement, from beat: Double, repeatSection: Bool) throws {
        setReference(PracticeTuning.reference)
        let lead = Double(arrangement.pickup), length = Double(arrangement.length)
        var events: [WSEvent] = []
        events.reserveCapacity(arrangement.notes.count*2)
        for note in arrangement.notes {
            let part = Int32(note.start < lead ? 5 : note.part.id)
            events.append(WSEvent(beat:note.start,part:part,pitch:Int32(note.pitch),velocity:Int32(note.velocity)))
            events.append(WSEvent(beat:note.end,part:part,pitch:Int32(note.pitch),velocity:0))
        }
        events.sort { $0.beat == $1.beat ? $0.velocity < $1.velocity : $0.beat < $1.beat }
        guard ws_play(state.pointer,events,Int32(events.count),beat,lead,length,repeatSection ? 1 : 0,Int32(arrangement.tempo)) != 0
        else { throw StudioError.diagnostic("Unable to prepare this section.") }
        if !engine.isRunning { try engine.start() }
    }
    func stop() { ws_stop(state.pointer) }
    func shutdown() { stop(); engine.stop() }
}

@MainActor
final class StandardsPlayer: ObservableObject {
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published private(set) var paused = false
    @Published private(set) var beat = 0
    @Published private(set) var countBeat = 0
    @Published private(set) var first = 0
    @Published private(set) var length = 0
    @Published var error: String?
    @Published var mix: Mix {
        didSet {
            rig?.apply(mix)
            if let data = try? JSONEncoder().encode(mix) { UserDefaults.standard.set(data,forKey:"wesMix4") }
        }
    }
    @Published private(set) var head: [HeadNote] = StandardChart.studies[0].studyHead
    func refreshHead() {
        head = HeadFiles.read(chart.title)?.notes ?? chart.studyHead
        if head.isEmpty && mix.strips[3].solo { mix.strips[3].solo = false }
        rebuild()
    }
    @Published var groove: Groove = .swing { didSet { if groove != oldValue && !restoring { if !manualKit { patch(.drums,groove.defaultKit,manual:false) }
        if !playing && !paused {
            if groove == .ballad && bpm == 116 { bpm = 72 }
            else if oldValue == .ballad && bpm == 72 { bpm = 116 }
        }
        remember(); rebuild() } } }
    @Published var shift = 0 { didSet { if shift != oldValue { remember(); rebuild() } } }
    @Published var bpm = 116 {
        didSet { if playing { rig?.setBPM(bpm) }; remember() }
    }
    @Published var countIn = UserDefaults.standard.object(forKey:"wesCountIn") as? Bool ?? true { didSet { UserDefaults.standard.set(countIn,forKey:"wesCountIn") } }
    @Published var repeating = true { didSet { rig?.setRepeat(repeating) } }
    private(set) var chart = StandardChart.studies[0]
    private var rig: BandRig?
    private var request = UUID()
    private var timer: Timer?
    private var lead = 0
    private var resumeBeat = 0.0
    private var taps: [TimeInterval] = []
    private var restoring = false
    private var manualKit = false
    private var chartKey: String { "wesPractice4." + chart.title }
    private func remember() {
        guard !restoring else { return }
        UserDefaults.standard.set(["kit":mix.strips[4].patch,"manualKit":manualKit,"tempo":bpm,"shift":shift,"groove":groove.rawValue,"first":first,"length":length],forKey:chartKey)
    }
    func tune(_ hz:Double) { rig?.setReference(hz) }
    func resetTune() {
        UserDefaults.standard.removeObject(forKey:chartKey)
        select(chart)
    }
    var bar: Int { beat/4 }
    var bars: Range<Int> { first..<(length == 0 ? chart.bars : min(first+length,chart.bars)) }
    var silent: Bool { mix.master == 0 || BandPart.allCases.allSatisfy { mix.gain($0) == 0 || ($0 == .horn && head.isEmpty) } }
    init() {
        if let data = UserDefaults.standard.data(forKey:"wesMix4"),let saved = try? JSONDecoder().decode(Mix.self,from:data),saved.valid { mix = saved }
        else { mix = Mix() }
        if !UserDefaults.standard.bool(forKey:"wesHead5") { mix.strips[3].muted = false; UserDefaults.standard.set(true,forKey:"wesHead5") }
    }
    func select(_ item: StandardChart) {
        stop()
        restoring = true
        defer { restoring = false }
        chart = item
        refreshHead()
        let saved = UserDefaults.standard.dictionary(forKey:chartKey) ?? [:]
        shift = min(6,max(-6,saved["shift"] as? Int ?? 0))
        bpm = min(260,max(40,saved["tempo"] as? Int ?? 116))
        groove = Groove(rawValue:saved["groove"] as? String ?? "") ?? .swing
        let legacy = saved["kit"] as? Int ?? (groove == .ballad ? 1 : 0)
        let explicit = saved["manualKit"] as? Bool ?? (legacy != (groove == .ballad ? 1 : 0))
        let custom = explicit && BandPart.drums.patches.indices.contains(legacy)
        patch(.drums, custom ? legacy : groove.defaultKit,manual:custom)
        length = max(0,min(item.bars,saved["length"] as? Int ?? 0))
        first = length == 0 ? 0 : max(0,min(item.bars-length,saved["first"] as? Int ?? 0))
        beat = first*4; resumeBeat = Double(beat)
        taps.removeAll(); error = nil
    }
    func region(_ size: Int) {
        if size == 0 { first = 0 }
        else { first = bar }
        length = min(size,chart.bars-first)
        seek(first)
    }
    func seek(_ index: Int) {
        guard (0..<chart.bars).contains(index) else { return }
        if length > 0 && !bars.contains(index) { first = min(index,max(0,chart.bars-length)) }
        beat = index*4; resumeBeat = Double(beat); countBeat = 0; remember()
        if playing { begin(withCount:false) }
        else { paused = false }
    }
    func setStart(_ index: Int) {
        first = max(0,min(index,chart.bars-1))
        length = min(length == 0 ? 4 : length,chart.bars-first)
        seek(first)
    }
    func setEnd(_ index: Int) {
        length = max(1,min(chart.bars,index+1)-first)
        seek(first)
    }
    func tap() {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = taps.last, now-last > 2 { taps.removeAll() }
        taps.append(now); taps = Array(taps.suffix(6))
        if taps.count > 1 { bpm = min(260,max(40,Int((60*Double(taps.count-1)/max(0.1,now-taps[0])).rounded()))) }
    }
    func patch(_ part: BandPart, _ index: Int, manual:Bool = true) {
        guard part.patches.indices.contains(index) else { return }
        do {
            try rig?.load(part,patch:index)
            mix.strips[part.id].patch = index
            if part == .drums { manualKit = manual; remember() }
            rig?.apply(mix)
        } catch { self.error = error.localizedDescription }
    }
    func toggle() {
        if loading { stop(); return }
        if playing {
            if let current = rig?.position {
                resumeBeat = Double(first*4)+max(0,current-Double(lead)).truncatingRemainder(dividingBy:Double(bars.count*4))
            }
            silence(); paused = true; countBeat = 0
        } else { begin(withCount:countIn && !paused) }
    }
    func stop() { silence(); countBeat = 0; beat = first*4; resumeBeat = Double(beat); paused = false }
    func shutdown() { stop(); rig?.shutdown(); rig = nil }
    private func silence() {
        request = UUID(); loading = false
        timer?.invalidate(); timer = nil
        rig?.stop(); playing = false
    }
    private func rebuild() {
        guard playing else { return }
        // Keep sub-beat position across feel and key edits.
        let played = max(0,(rig?.position ?? 0)-Double(lead))
        resumeBeat = Double(first*4)+played.truncatingRemainder(dividingBy:Double(bars.count*4))
        begin(withCount:false)
    }
    private func begin(withCount: Bool) {
        silence()
        error = nil
        if let rig { launch(rig,withCount:withCount); return }
        let token = request, saved = mix
        loading = true
        Task {
            do {
                let fresh = try await Task.detached(priority:.userInitiated) {
                    try BandRig.checkAudio()
                    return try BandRig(mix:saved)
                }.value
                guard token == request else { fresh.shutdown(); return }
                for p in BandPart.allCases { try fresh.load(p,patch:mix.strips[p.id].patch) }
                rig = fresh; loading = false
                launch(fresh,withCount:withCount)
            } catch { if token == request { loading = false; self.error = error.localizedDescription } }
        }
    }
    private func launch(_ rig: BandRig, withCount: Bool) {
        do {
            let offset = max(0,resumeBeat-Double(first*4))
            let hasLead = withCount && offset < 0.01
            let music = BandArrangement(chart:chart,bars:bars,shift:shift,groove:groove,bpm:bpm,countIn:hasLead,melody:head)
            lead = music.pickup
            rig.apply(mix)
            try rig.start(music,from:offset,repeatSection:repeating)
            playing = true; paused = false; countBeat = lead == 0 ? 0 : 1
            let t = Timer(timeInterval:1/30,repeats:true) { [weak self] _ in
                Task { @MainActor in self?.sync() }
            }
            RunLoop.main.add(t,forMode:.common); timer = t
        } catch { self.error = error.localizedDescription; stop() }
    }
    private func sync() {
        guard playing,let rig else { return }
        let current = max(0,rig.position)
        let pre = current < Double(lead) ? Int(current)+1 : 0
        if pre != countBeat { countBeat = pre }
        let body = max(0,Int(current)-lead)
        if !repeating && body >= bars.count*4 { stop(); return }
        let next = first*4 + body%(bars.count*4)
        if next != beat { beat = next }
    }
}
