import Foundation

public struct Strike:Sendable {
    public let beat:Double
    public let midi:Int
    public init(_ beat:Double,_ midi:Int){self.beat=beat;self.midi=midi}
}
public struct Take:Sendable {
    public var notes = [Strike]()
    public var levels = [Double]()
    public var chords = [Int: Set<Int>]()
    public var hits = Set<Int>()
    public init(){}
}
public struct Review:Codable {
    public var passed = false
    public var summary = ""
    public var harmony = "—", swing = "—", space = "—"
    public init(){}
}
public struct Rehearsal {
    public let id,key,bpm:Int
    public let chart:StandardChart
    public let targets:[HeadNote]
    public let quality:JazzQuality
    public let line:Int
    public let rests:Set<Int>
    public init(_ id:Int,key:Int=0,quality:JazzQuality = .major7,line:Int=0,string:Int=0,rests:Set<Int>=[],swingTempo:Int=110) {
        self.id=id; self.key=key; self.quality=quality; self.line=line; self.rests=rests
        bpm = [80,72,70,swingTempo,90,80,80,80,88,88,88,100,84,92,80][id]
        let count = [4,4,4,4,4,4,12,32,32,32,8,4,4,8,4][id]
        let form = (7...9).contains(id)
        let vamp = [0,1,2,3,4,5,12].contains(id)
        let changes = (form ? JazzProgression.form : .iiVI).bars
        let events = (0..<count).map { i -> StandardEvent in
            let bar = changes[i%changes.count]
            return StandardEvent(i*4,vamp ? 0 : bar.root,vamp ? ([1,5].contains(id) ? quality.rawValue : "maj7") : bar.quality.rawValue)
        }
        chart = form ? StandardChart.studies[2] : StandardChart(title:"Practice",bars:count,events:events)
        var reference = [HeadNote]()
        let root = 60+key
        switch id {
        case 2:
            let low = string == 0 ? 40 : 45
            let base = low+(key-low+120)%12
            reference = [0,2,4,5,7,9,11,12,11,9,7,5,4,2,0].enumerated().map { HeadNote(Double($0.offset),0.76,base+$0.element) }
        case 3:
            for i in 0..<32 { reference.append(HeadNote(Double(i/2)+(i%2 == 0 ? 0 : 0.64),0.2,root)) }
        case 5:
            for i in 0..<16 { reference.append(HeadNote(Double(i),0.7,root-12+quality.tones[[0,1,2,3,3,2,1,0][i%8]])) }
        case 6:
            for i in 0..<12 { reference.append(HeadNote(Double(i*4),2,root+[0,-1,-1,-1][i%4])) }
        case 7: reference = chart.studyHead.map { HeadNote($0.beat,$0.length,$0.note+key) }
        case 11:
            let degrees = [[5,9,12,10,11,14,17,15,16,12],[9,7,12,10,11,9,17,15,16,19],[5,2,7,5,4,14,13,11,12,7]]
            let times = [0.0,1,3,3.64,4,5,7,7.64,8,9.64]
            for (i,d) in degrees[line%3].enumerated(){ reference.append(HeadNote(times[i],0.33,root-12+d)) }
        case 12:
            let pitches = [0,2,4,7,9,11]
            var generator = line+7
            for t in [0.0,1,1.64,3,4,5.64,6] {
                generator = (generator*48271)%2147483647
                reference.append(HeadNote(t,0.42,root+pitches[generator%6]))
            }
        default:break
        }
        targets=reference
    }
    public func tones(_ bar:Int, shells:Bool=false)->Set<Int> {
        let e = chart.chord(max(0,bar*4))
        return Set((shells ? e.formula.defining : e.formula.tones).map { ($0+e.r+key)%12 })
    }
    public func backing(model:Bool)->BandArrangement {
        let tune = (model || id == 12) ? targets.map { HeadNote($0.beat,$0.length,$0.note-key) } : []
        let band = BandArrangement(chart:chart,bars:0..<chart.bars,shift:key,groove:.swing,bpm:bpm,countIn:true,melody:tune)
        var notes = band.notes.filter { n in
            if n.start < 4 || n.part == .horn {return true}
            if id == 3 || id == 2 || id == 1 {return false}
            return n.part != .guitar
        }
        if [1,2,3].contains(id) {
            for i in 0..<16 where id != 3 || i%2 == 1 { notes.append(BandNote(.drums,37,Double(4+i),Double(4+i)+0.15,79)) }
        }
        return BandArrangement(notes:notes,length:band.length,pickup:4,tempo:bpm)
    }
    public func judge(_ take:Take,gate:Double)->Review {
        var r = Review()
        let n = take.notes.filter { $0.beat >= (id == 12 ? 7.8 : -0.25) && $0.beat < Double(chart.bars*4) }
        func bar(_ x:Strike)->Int { max(0,min(chart.bars-1,Int((x.beat+0.12)/4))) }
        func inside(_ x:Strike)->Bool { tones(bar(x)).contains(x.midi%12) }
        func strong(_ x:Strike)->Bool { abs(x.beat-(x.beat/2).rounded()*2)<0.22 }
        func pct(_ a:Int,_ b:Int)->String { "\(Int((100*Double(a)/Double(max(1,b))).rounded()))%" }
        let down = n.filter(strong)
        if !down.isEmpty { r.harmony = pct(down.filter(inside).count,down.count) }
        if !take.levels.isEmpty { r.space = pct(take.levels.filter{$0 < gate}.count,take.levels.count) }
        var fractions = [Double]()
        for (x,y) in zip(n,n.dropFirst()) where abs(x.beat-x.beat.rounded()) < 0.15 && (0.32...0.85).contains(y.beat-x.beat) {
            fractions.append(y.beat-x.beat)
        }
        if !fractions.isEmpty {
            let avg = fractions.reduce(0,+)/Double(fractions.count)
            r.swing = String(format:"%.0f%% · %+.0f ms",avg*100,(avg-0.64)*60000/Double(bpm))
        }
        let correct = n.filter(inside).count
        let bars = Set(n.map(bar))
        let ms = 60000/Double(bpm)
        switch id {
        case 1:
            r.passed = !take.chords.isEmpty
            r.summary = r.passed ? "All required tones rang together for a beat." : "Mute the unused strings and hold the whole shape longer."
        case 3:
            var pairs=0
            for i in 0..<16 {
                let pair = n.filter { abs($0.beat-Double(i)-0.32)<0.48 }
                if pair.count == 2 && pair.allSatisfy({$0.midi%12 == key}) && (0.60...0.67).contains(pair[1].beat-pair[0].beat) { pairs += 1 }
            }
            r.passed = pairs == 16 && n.count == 32; r.summary = "\(pairs) of 16 pairs swung in range. \(n.count) of 32 attacks heard."
        case 4:
            let rest = take.levels.suffix(take.levels.count/2)
            let quiet = rest.filter { $0 < gate }.count
            r.passed = !rest.isEmpty && quiet*4 >= 3*rest.count && n.contains{$0.beat<4} && n.contains{(4..<8).contains($0.beat)}
            r.summary = "\(pct(quiet,rest.count)) quiet in the last two bars. Play in both opening bars."
        case 5,9:
            let coverage = bars.union(rests).count
            r.passed = !n.isEmpty && coverage == chart.bars && (id == 5 ? correct == n.count && Set(n.map{$0.midi%12}).count == 4 : correct*10 >= 9*n.count)
            r.summary = "\(correct) of \(n.count) notes fit. \(coverage) of \(chart.bars) bars covered."
        case 6:
            let hit = n.filter { x in
                let e = chart.chord(bar(x)*4)
                return abs(x.beat-Double(bar(x)*4))*ms <= 80 && [e.formula.tones[1],e.formula.tones[3]].contains((x.midi-key-e.r+120)%12)
            }
            let landed = Set(hit.map(bar)).count
            r.passed = landed == 12 && n.count == 12; r.summary = "\(landed) of 12 downbeats landed on a third or seventh."
        case 8:
            r.passed = take.chords.count >= 29 && take.hits.count == 32
            r.summary = "\(take.chords.count) correct shells. \(32-take.hits.count) bars without a fresh chord."
        case 10:
            var resolutions=0,errors=0
            for (i,x) in n.enumerated() {
                if strong(x) { if !inside(x) {errors += 1}; continue }
                if [0,2,4,5,7,9,11].contains((x.midi-key+120)%12) {continue}
                if i+1<n.count && abs(n[i+1].midi-x.midi)==1 && inside(n[i+1]) && n[i+1].beat-x.beat <= 1.15 { resolutions+=1 }
                else { errors+=1 }
            }
            r.passed = resolutions>=4 && errors==0 && !down.isEmpty
            r.summary = "\(resolutions) chromatic resolutions, \(errors) missed targets."
        case 13:
            let first = n.filter{$0.beat<16}.count, last = n.count-first
            let clashes = n.filter { abs($0.beat-Double(bar($0)*4))<0.20 && !inside($0) }.count
            let mid = take.levels.count/2
            func rms(_ levels:ArraySlice<Double>)->Double {10*log10(max(1e-8,levels.reduce(0){ $0+pow(10,$1/10) }/Double(max(1,levels.count))))}
            r.passed = first>0 && last*2>=first*3 && clashes==0
            r.summary = String(format:"%d → %d notes · %.1f → %.1f dB · %d downbeat clashes",first,last,rms(take.levels.prefix(mid)),rms(take.levels.suffix(mid)),clashes)
        default:
            var available = Set(n.indices), pitches=0,timing=0,previous:Int?
            for (j,target) in targets.enumerated() {
                let beat = target.beat+(id == 12 ? 8 : 0)
                guard let i = available.min(by:{abs(n[$0].beat-beat)<abs(n[$1].beat-beat)}), abs(n[i].beat-beat)<0.48 else { continue }
                available.remove(i)
                if abs(n[i].beat-beat)*ms <= (id == 2 ? 50 : 100) { timing+=1 }
                if id == 11 && j>0 {
                    if let prev = previous,n[i].midi-prev == target.note-targets[j-1].note { pitches+=1 }
                } else if n[i].midi == target.note { pitches+=1 }
                previous = n[i].midi
            }
            let total = max(n.count,targets.count)
            let limit = id == 7 ? 85 : id == 11 ? 90 : 100
            r.passed = total>0 && pitches*100>=total*limit && timing*100>=total*(id == 7 ? 80 : limit)
            r.summary = "\(pct(pitches,total)) pitch · \(pct(timing,total)) timing · \(n.count) of \(targets.count) attacks."
        }
        return r
    }
}

public enum ListeningEstimate {
    public static func gate(_ levels:[Double])->Double? {
        let sorted = levels.filter(\.isFinite).sorted()
        guard sorted.count >= 20 else {return nil}
        let floor = sorted[sorted.count*9/10]
        guard floor < -33 else {return nil}
        return min(-24,max(-75,(floor+9).rounded()))
    }
    public static func timing(_ offsets:[Double])->Double? {
        let sorted = offsets.filter { (-80...200).contains($0) }.sorted()
        guard sorted.count >= 5 else {return nil}
        let median = sorted[sorted.count/2]
        guard sorted.filter({abs($0-median)<45}).count >= 5 else {return nil}
        return (median/5).rounded()*5
    }
}
