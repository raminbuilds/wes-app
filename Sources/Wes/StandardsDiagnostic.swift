import Foundation
import AVFoundation
#if canImport(WesSampler)
import WesSampler
#endif
#if canImport(MusicCore)
import MusicCore
#endif

@MainActor enum StandardsDiagnostic {
    // Repeat the same kick/snare figure without restarting the sampler or the clock.
    private static func checkLiveKit() throws {
        let bank = Bundle.main.url(forResource:"GeneralUser-GS",withExtension:"sf2") ??
            URL(fileURLWithPath:"Resources/GeneralUser-GS.sf2")
        guard let synth = ws_create(bank.path) else {throw StudioError.bank}
        defer {ws_free(synth)}
        ws_gain(synth,4,1,0)
        let hits = (0..<4).flatMap { beat -> [WSEvent] in
            [36,38].map { WSEvent(beat:Double(beat),part:4,pitch:Int32($0),velocity:95) }
        }
        guard ws_play(synth,hits,Int32(hits.count),0,0,4,0,120) != 0 else {throw StudioError.audio}
        func render(_ index:Int) throws -> [Float] {
            let program = BandPart.drums.patches[index].program
            guard ws_patch(synth,4,128,Int32(program)) != 0 else {throw StudioError.bank}
            var l = [Float](repeating:0,count:22050), r = l
            ws_render(synth,&l,&r,22050)
            return Array(l[900..<9000])
        }
        let jazz = try render(0), standard = try render(Groove.straight.defaultKit), back = try render(0)
        func distance(_ other:[Float])->Float { zip(jazz,other).reduce(Float(0)) { $0 + abs($1.0-$1.1) } }
        guard distance(standard)>1, distance(back)<distance(standard)*0.1, abs(ws_position(synth)-3)<0.001 else {
            throw StudioError.diagnostic("Live drum kit switch failed")
        }
        print("Live Jazz → Standard → Jazz kit change passed")
    }
    private static func checkTuning() throws {
        let bank = Bundle.main.url(forResource:"GeneralUser-GS",withExtension:"sf2") ??
            URL(fileURLWithPath:"Resources/GeneralUser-GS.sf2")
        guard let synth = ws_create(bank.path) else { throw StudioError.bank }
        defer { ws_free(synth) }
        ws_gain(synth,0,0.6,0)
        var left = [Float](repeating:0,count:16384), right = left
        var attack = WSEvent(beat:0,part:0,pitch:69,velocity:88)
        var ratio:Double?
        for hz in [440.0,432,448,440] {
            ws_reference(synth,hz)
            guard ws_play(synth,&attack,1,0,0,4,0,120) != 0 else { throw StudioError.audio }
            ws_render(synth,&left,&right,16384)
            guard let pitch = PitchDetector.detect(Array(left.suffix(8192)),sampleRate:44100),
                  abs(pitch-hz)<6 else { throw StudioError.diagnostic("Missing A4 during tuning check") }
            let scale = pitch/hz
            if let ratio, abs(scale-ratio)>0.004 { throw StudioError.diagnostic("Sampled reference pitch did not follow A4") }
            ratio = scale
        }
        print("Sampler followed reference changes and returned to A440")
    }
    static func runIfRequested() {
        guard CommandLine.arguments.contains("--standards-check") else { return }
        do {
            try BandRig.checkAudio()
            try checkLiveKit()
            try checkTuning()
            // Two isolated test notes separated by a rest at 96 ticks per quarter.
            let midi = Data([77,84,104,100,0,0,0,6,0,0,0,1,0,96,77,84,114,107,0,0,0,20,
                             48,144,60,76,48,128,60,0,96,144,64,68,96,128,64,0,0,255,47,0])
            let fixture = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mid")
            try midi.write(to:fixture)
            defer {try? FileManager.default.removeItem(at:fixture)}
            let lines = try HeadFiles.tracks(fixture)
            try? FileManager.default.removeItem(at:fixture)
            guard lines.count == 1,lines[0].map(\.note) == [60,64],lines[0].map(\.beat) == [0.5,2],
                  lines[0].map(\.length) == [0.5,1] else { throw StudioError.diagnostic("MIDI timing check failed") }
            print("MIDI note, duration and timing checks passed")
            for url in [SongBook.cache] + SongBook.previous where CommandLine.arguments.contains("--check-local-library") && FileManager.default.fileExists(atPath:url.path) {
                let items = try SongBook.read(url)
                print("Read \(items.count) valid local charts")
                break
            }
            let chart = StandardChart.studies[0]
            var mix = Mix()
            var rig = try BandRig(mix:mix,offline:true)
            let buffer = AVAudioPCMBuffer(pcmFormat:rig.engine.manualRenderingFormat,frameCapacity:1024)!
            func measure(_ beats: Int, file: AVAudioFile? = nil) throws -> [Float] {
                var peaks = [Float](repeating:0,count:beats)
                let sampleCount = beats*22050
                var rendered = 0, retries = 0
                while rendered < sampleCount {
                    let result = try rig.engine.renderOffline(UInt32(min(1024,sampleCount-rendered)),to:buffer)
                    guard result == .success,buffer.frameLength > 0 else {
                        retries += 1
                        if retries > 20 { throw StudioError.diagnostic("Rendering stalled") }
                        continue
                    }
                    try file?.write(from:buffer)
                    for ch in 0..<2 {
                        let p = buffer.floatChannelData![ch]
                        for k in 0..<Int(buffer.frameLength) {
                            let b = (rendered+k)/22050
                            guard p[k].isFinite else { throw StudioError.diagnostic("Invalid audio") }
                            peaks[b] = max(peaks[b],abs(p[k]))
                        }
                    }
                    rendered += Int(buffer.frameLength)
                }
                return peaks
            }
            try rig.engine.start()
            _ = try measure(2)
            for p in BandPart.allCases {
                for (i,patch) in p.patches.enumerated() {
                    mix.voices([p]); mix.room = 0
                    try rig.load(p,patch:i); rig.apply(mix)
                    rig.engine.reset()
                    let music = BandArrangement(chart:chart,bars:0..<2,shift:-2,groove:.swing,bpm:120,countIn:false)
                    try rig.start(music,from:0,repeatSection:false)
                    let peaks = try measure(4)
                    rig.stop()
                    print(patch.name,peaks)
                    guard (peaks.max() ?? 0) > 0.001 else { throw StudioError.diagnostic("Silent \(patch.name)") }
                }
                try rig.load(p,patch:0)
            }
            // Catch missing downbeats, voices stolen by other parts, and clock drift.
            let study = StandardChart.studies[2]
            let phrase = BandArrangement(chart:study,bars:0..<8,shift:0,groove:.swing,bpm:120,countIn:false)
            for p in BandPart.allCases {
                mix = Mix(); mix.voices([p]); mix.room = 0
                rig.apply(mix); rig.engine.reset()
                try rig.start(phrase,from:0,repeatSection:false)
                let peaks = try measure(32)
                let struck = Set(phrase.notes.filter { $0.part == p }.map { Int($0.start) })
                let missing = struck.filter { peaks[$0] < 0.005 }
                guard missing.isEmpty else { throw StudioError.diagnostic("Missing \(p) on beats \(missing)") }
                print(p, "verified", struck.count, "active beats")
                rig.stop()
            }
            mix = Mix(); rig.apply(mix)
            try rig.start(phrase,from:29.25,repeatSection:true)
            _ = try measure(4)
            guard abs(rig.position-1.25) < 0.001 else { throw StudioError.diagnostic("Seek or loop drift") }
            rig.setBPM(90)
            _ = try measure(4)
            guard abs(rig.position-4.25) < 0.001 else { throw StudioError.diagnostic("Tempo drift") }
            rig.setRepeat(false)
            _ = try measure(40)
            guard rig.position == 32 else { throw StudioError.diagnostic("Playback failed to end") }
            rig.stop()
            for style in Groove.allCases {
                mix = Mix(); mix.voices(BandPart.allCases)
                try rig.load(.drums,patch:style.defaultKit)
                rig.apply(mix); rig.engine.reset()
                let music = BandArrangement(chart:chart,bars:0..<2,shift:0,groove:style,bpm:120,countIn:true)
                try rig.start(music,from:0,repeatSection:true)
                let peaks = try measure(22)
                print(style.rawValue,peaks)
                guard peaks.allSatisfy({ $0 > 0.0001 && $0 < 1.01 }) else { throw StudioError.diagnostic("Level outside expected range") }
                mix.voices([]); mix.room = 0; rig.apply(mix)
                let silent = try measure(6)
                guard silent.last! < 0.00001 else { throw StudioError.diagnostic("Mute failed \(silent)") }
                rig.stop()
            }
            if let i = CommandLine.arguments.firstIndex(of:"--example"), i+1 < CommandLine.arguments.count {
                let url = URL(fileURLWithPath:CommandLine.arguments[i+1])
                guard !FileManager.default.fileExists(atPath:url.path) else { throw StudioError.diagnostic("Output already exists") }
                let demo = StandardChart.studies[2]
                mix = Mix(); mix.voices(BandPart.allCases)
                rig.shutdown()
                rig = try BandRig(mix:mix,offline:true)
                try rig.engine.start()
                _ = try measure(2)
                let feel = CommandLine.arguments.contains("--brushes") ? Groove.ballad : Groove.bossa
                try rig.load(.drums,patch:feel.defaultKit)
                rig.apply(mix)
                let arrangement = BandArrangement(chart:demo,bars:0..<8,shift:0,groove:feel,bpm:feel == .ballad ? 72 : 120,countIn:false)
                var settings = buffer.format.settings
                settings[AVLinearPCMIsNonInterleaved] = false
                let file = try AVAudioFile(forWriting:url,settings:settings)
                try rig.start(arrangement,from:0,repeatSection:false)
                let levels = try measure(feel == .ballad ? 57 : 35,file:file)
                print("Example peaks", levels)
                rig.stop()
            }
            rig.shutdown()
            print("Wes audio diagnostics passed")
            fflush(stdout); exit(0)
        } catch { print(error.localizedDescription); fflush(stdout); exit(1) }
    }
}
