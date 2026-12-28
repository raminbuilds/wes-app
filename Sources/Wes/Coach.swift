import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

@MainActor final class Coach:ObservableObject {
    @Published var running = false
    @Published var audition = false
    @Published var loading = false
    @Published var beat = -4
    @Published var heard = 0
    @Published var result = Review()
    @Published var status = ""
    @Published var root = 40
    @Published var string = 0
    @Published var gate = UserDefaults.standard.object(forKey:"practiceGate") as? Double ?? -54 {
        didSet { UserDefaults.standard.set(gate,forKey:"practiceGate") }
    }
    @Published var compensation = UserDefaults.standard.double(forKey:"practiceTiming") {
        didSet { UserDefaults.standard.set(compensation,forKey:"practiceTiming") }
    }
    struct Attempt:Codable {
        let time:Date, context:String, report:Review
    }
    func history(_ id:Int)->[Attempt] {
        guard let data = UserDefaults.standard.data(forKey:"attempts.\(id)") else { return [] }
        return (try? JSONDecoder().decode([Attempt].self,from:data)) ?? []
    }
    private func rememberTake() {
        var context = "\(Music.name(60+plan.key,octave:false)) · \(plan.bpm) bpm"
        if [1,5].contains(plan.id) { context += " · \(plan.quality.rawValue)" }
        if [1,2].contains(plan.id) { context += " · string \(6-bass)" }
        if [11,12].contains(plan.id) { context += " · line \(plan.line+1)" }
        if plan.id == 9 { context += " · rests \(plan.rests.sorted())" }
        if plan.id == 0 { context = "Root sprint" }
        let recent = [Attempt(time:Date(), context:context, report:result)] + Array(history(plan.id).prefix(19))
        if let data = try? JSONEncoder().encode(recent) { UserDefaults.standard.set(data,forKey:"attempts.\(plan.id)") }
    }
    @Published var key = 0
    @Published var bass = 0
    @Published var line = 0
    @Published var tempo = 110
    @Published var quality = JazzQuality.major7
    @Published var rests = Set<Int>()
    @Published var attempts = 0
    private var previousLevel = -80.0, attack = -100.0, held:Double?
    private var pending:Double?, promptTime = 0.0
    private var sprintMask = 0
    private var rig:BandRig?
    private var take = Take()
    private var timer:Timer?
    private var token = UUID()
    private weak var input:GuitarInput?
    private var plan = Rehearsal(0)
    var now:Double { ProcessInfo.processInfo.systemUptime }
    func make(_ id:Int)->Rehearsal { Rehearsal(id,key:key,quality:quality,line:line,string:bass,rests:rests,swingTempo:tempo) }
    func mask(_ id:Int)->Int { UserDefaults.standard.integer(forKey:"course5.\(id).\(id == 11 ? line : 0)") }
    func stop() {
        token = UUID(); timer?.invalidate(); timer = nil
        input?.onPracticeFrame = nil; input?.enableChordRecognition(false); input = nil
        rig?.stop(); running = false; loading = false; beat = -4
    }
    func close() { stop(); rig?.shutdown(); rig = nil }
    func start(_ id:Int,_ guitar:GuitarInput,model:Bool) {
        stop(); plan = make(id); audition = model
        if !model && !guitar.running { guitar.start(); status = "Once input is on, press Check take."; return }
        input = guitar; take = Take(); heard=0; status=""; result=Review()
        pending=nil; previousLevel = -80; attack = -100; held=nil
        if id == 0 { sprintMask=0; running = true; prompt(); listen(); tick(); return }
        let request = token
        loading = true
        Task {
            do {
                if rig == nil {
                    let candidate = try await Task.detached(priority:.userInitiated) { () throws -> BandRig in
                        var mix = Mix(); mix.voices(BandPart.allCases)
                        try BandRig.checkAudio()
                        return try BandRig(mix:mix)
                    }.value
                    guard request == token else { candidate.shutdown(); return }
                    rig = candidate
                }
                guard request == token,let rig else {return}
                if id == 12 && !model { attempts += 1 }
                if id == 1 || id == 8 { guitar.enableChordRecognition(!model) }
                try rig.start(plan.backing(model:model),from:0,repeatSection:false)
                loading = false; running = true
                if !model { listen() }
                tick()
            } catch { status = error.localizedDescription; stop() }
        }
    }
    func prompt() {
        string = Int.random(in:0...1)
        let base = [40,45][string]
        var next = root
        while next == root { next = base+Int.random(in:0...11) }
        root=next; promptTime=now
    }
    private func tick() {
        timer = Timer.scheduledTimer(withTimeInterval:1/40,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.update() }
        }
    }
    private func update() {
        guard running else { return }
        if !audition && input?.running != true { stop(); status = "Input stopped. Check your device."; return }
        if plan.id == 0 {
            if now-promptTime>2.64 { sprintMask=0; heard=0; status="Time’s up. Start a new streak."; prompt() }
            return
        }
        guard let rig else { return }
        let b = Int(rig.position+0.00001)-4
        if b != beat {
            beat = b
            if b>=0 && !audition { result=plan.judge(take,gate:gate) }
        }
        if b>=plan.chart.bars*4 { finish() }
    }
    private func finish() {
        if !audition {
            if plan.id == 0 { result.passed=true;result.summary="Ten consecutive notes in tune and on time." }
            else {result=plan.judge(take,gate:gate)}
            if result.passed {
                let bits = mask(plan.id) | (plan.id == 0 ? sprintMask : (1<<key))
                UserDefaults.standard.set(bits,forKey:"course5.\(plan.id).\(plan.id == 11 ? line : 0)")
                status = "Take passed"
            } else { status = "Try once more" }
            rememberTake()
            if plan.id == 12 && (attempts>=3 || result.passed) { line = Int.random(in:0..<99999); attempts=0; status += " · New call ready" }
            if let data = try? JSONEncoder().encode(result) { UserDefaults.standard.set(data,forKey:"report5.\(plan.id)") }
        }
        stop()
    }
    private func listen() {
        input?.onPracticeFrame = { [weak self] time,envelope,pitch,chord in
            self?.frame(time,envelope,pitch,chord)
        }
    }
    private func frame(_ time:Double,_ envelope:[Double],_ pitch:Pitch?,_ chord:[Int]?) {
        guard running else {return}
        let rate = Double(plan.bpm)/60
        let b = (rig?.position ?? 4)-4-(now-time+compensation/1000)*rate
        for (i,db) in envelope.enumerated() {
            let t = time-Double(7-i)*0.005
            if db>gate && (previousLevel <= gate || db-previousLevel>6) && t-attack>0.105 {
                pending=t; attack=t
            }
            previousLevel=db
            if b>=0 { take.levels.append(db) }
        }
        if let at = pending,time-at >= 0.055 {
            if let p = pitch, time-at < 0.158 {
                pending=nil
                if plan.id == 0 {
                    if p.midi == root && abs(p.cents)<=15 && at>=promptTime && at-promptTime<=2.5 {
                        sprintMask |= 1<<(root%12); heard+=1; status="In tune"
                    } else { sprintMask=0; heard=0; status="Heard \(Music.name(p.midi)) · \(Int(p.cents)) cents. Reset." }
                    if heard == 10 {finish()} else {prompt()}
                    return
                }
                let moment = b-(time-at)*rate
                if moment >= -0.25 && (plan.id != 12 || moment >= 7.8) {
                    take.notes.append(Strike(moment,p.midi));heard=take.notes.count
                }
            } else if time-at>=0.158 { pending=nil }
        }
        if let chord, b>=0 {
            let bar = min(plan.chart.bars-1,Int(b/4))
            let pitchClasses = Set(chord.map{$0%12})
            if pitchClasses.count >= 3 && b-(time-attack)*rate >= Double(bar*4)-0.16 {take.hits.insert(bar)}
            if plan.tones(bar,shells:true).isSubset(of:pitchClasses) {
                if held == nil {held=b}
                if plan.id == 8 && take.hits.contains(bar) || plan.id == 1 && b-(held ?? b)>=1 {
                    take.chords[bar]=pitchClasses
                    if plan.id == 1 {finish()}
                }
            } else {held=nil}
        }
    }
}
