import XCTest
#if SWIFT_PACKAGE
@testable import MusicCore
#endif

final class EnsembleTests: XCTestCase {
    func testChartValidationAndBeatLookup() {
        let chart = StandardChart(title:"Exercise",bars:3,events:[.init(0,2,"m7"), .init(2,7,"7"), .init(4,0,"maj7")])
        XCTAssertTrue(chart.valid)
        XCTAssertEqual(chart.chord(1).r,2)
        XCTAssertEqual(chart.chord(2).r,7)
        XCTAssertEqual(chart.chord(10).r,0)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:2,events:[.init(8,0,"")]).valid)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:2,events:[.init(1,0,""),.init(0,0,"")]).valid)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:Int.max,events:[]).valid)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:2,events:[.init(-1,0,"")]).valid)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:2,events:[.init(0,13,"")]).valid)
        XCTAssertFalse(StandardChart(title:"Invalid",bars:2,events:[.init(0,0,"??")]).valid)
    }
    func testAllGroovesAndSections() {
        for chart in StandardChart.studies {
            XCTAssertTrue(chart.valid)
            for groove in Groove.allCases {
                for shift in [-6,0,6] {
                    let band = BandArrangement(chart:chart,bars:1..<4,shift:shift,groove:groove,bpm:220,countIn:true)
                    XCTAssertEqual(band.notes.filter { $0.start < 4 }.count,4)
                    XCTAssertEqual(band.length,12)
                    XCTAssertTrue(band.notes.allSatisfy { $0.start >= 0 && $0.end < 16 && $0.end > $0.start })
                    for part in BandPart.allCases {
                        XCTAssertTrue(band.notes.contains { $0.start >= 4 && $0.part == part })
                    }
                    let bass = band.notes.first { $0.part == .bass }!
                    XCTAssertEqual(bass.pitch%12,(chart.chord(4).r+shift+12)%12)
                    for n in band.notes where n.part != .bass && n.part != .drums {
                        let chord = chart.chord(Int(n.start))
                        let allowed = chord.formula.tones.map { ($0+chord.r+shift+12)%12 }
                        XCTAssertTrue(allowed.contains(n.pitch%12),"\(chord) \(n)")
                    }
                }
            }
        }
    }
    func testBassAndSplitChord() {
        let chart = StandardChart(title:"Study",bars:1,events:[.init(0,0,"maj7",bass:4),.init(2,5,"7")])
        for g in Groove.allCases {
            let band = BandArrangement(chart:chart,bars:0..<1,shift:0,groove:g,bpm:80,countIn:false)
            XCTAssertEqual(band.notes.first(where:{ $0.part == .bass })!.pitch%12,4)
            XCTAssertEqual(band.notes.first(where:{ $0.part == .bass && $0.start >= 2 })!.pitch%12,5)
        }
    }
    func testFretboardReductions() {
        for q in ChordFormula.all {
            for root in 0..<12 {
                let e = StandardEvent(0,root,q.suffix)
                let shapes = CompShape.options(for:e,shift:0)
                XCTAssertFalse(shapes.isEmpty,"\(root) \(q.suffix)")
                for s in shapes {
                    XCTAssertEqual(s.notes.first!%12,root)
                    XCTAssertTrue(s.notes.allSatisfy { n in q.tones.map { ($0+root)%12 }.contains(n%12) })
                    XCTAssertLessThanOrEqual(s.frets.max()!-s.first,4)
                }
            }
        }
    }
    func testSoloMuteAndPresets() throws {
        var mix = Mix()
        XCTAssertTrue(mix.valid)
        mix.voices([.guitar,.bass,.drums])
        XCTAssertEqual(mix.gain(.piano),0)
        mix.strips[1].solo = true
        XCTAssertGreaterThan(mix.gain(.guitar),0)
        XCTAssertEqual(mix.gain(.bass),0)
        mix.strips[2].solo = true
        XCTAssertGreaterThan(mix.gain(.bass),0)
        mix.strips[2].level = 0
        XCTAssertEqual(mix.gain(.bass),0)
        XCTAssertEqual(try JSONDecoder().decode(Mix.self,from:JSONEncoder().encode(mix)),mix)
        mix.strips[2].patch = -1
        XCTAssertFalse(mix.valid)
    }
}

extension EnsembleTests {
    func testBossaInterlockingParts() {
        let chart = StandardChart(title:"Timing",bars:2,events:[.init(0,0,"maj7"),.init(4,5,"maj7")])
        let band = BandArrangement(chart:chart,bars:0..<2,shift:0,groove:.bossa,bpm:120,countIn:false)
        func slots(_ part:BandPart,_ pitch:Int? = nil)->[Int] {
            let hits = band.notes.filter { $0.part == part && (pitch == nil || $0.pitch == pitch) }
            return Set(hits.map { Int(($0.start*2).rounded()) }).sorted()
        }
        XCTAssertEqual(slots(.guitar),[0,3,6,9,11,14])
        XCTAssertEqual(slots(.piano),[0,5,8,13])
        XCTAssertEqual(slots(.drums,37),[0,3,6,10,13])
        XCTAssertEqual(slots(.drums,36),slots(.bass))
        XCTAssertEqual(BandPart.drums.patches[Groove.straight.defaultKit].program,0)
    }
}
