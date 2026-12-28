import XCTest
#if SWIFT_PACKAGE
@testable import MusicCore
#endif

final class RehearsalTests:XCTestCase {
    func testBackingOnlyAndMelodyTiming() {
        let chart=StandardChart(title:"Test",bars:2,events:[StandardEvent(0,0,"maj7")])
        func play(_ melody:[HeadNote]?) -> [BandNote] {
            BandArrangement(chart:chart,bars:1..<2,shift:2,groove:.bossa,bpm:110,countIn:true,melody:melody).notes.filter{$0.part == .horn}
        }
        XCTAssertTrue(play(nil).isEmpty)
        let events = play([HeadNote(3.5,1,60),HeadNote(5.5,1,66,87),HeadNote(8,1,79)])
        XCTAssertEqual(events.map(\.pitch),[62,68])
        XCTAssertEqual(events.map(\.start),[4,5.5])
        XCTAssertEqual(events[0].end,4.5)
        XCTAssertEqual(events[1].velocity,87)
    }
    func testGrooves() {
        func hits(_ feel:Groove)->Set<Int> {
            let band = BandArrangement(chart:StandardChart.studies[0],bars:0..<2,shift:0,groove:feel,bpm:110,countIn:false)
            return Set(band.notes.filter{$0.part == .drums}.map(\.pitch))
        }
        XCTAssertTrue(Set([56,67,68,82,37]).isSubset(of:hits(.bossa)))
        XCTAssertTrue(Set([38,39,40]).isSubset(of:hits(.ballad)))
        XCTAssertFalse(hits(.swing).contains(40))
        XCTAssertEqual(BandPart.horn.patches.count,8)
    }
    func testAccurateAndLateTakes() {
        for id in [2,3,5,6,7,11,12] {
            for key in 0..<12 {
                let plan = Rehearsal(id,key:key)
                var take = Take()
                take.notes = plan.targets.map { Strike($0.beat+(id==12 ? 8 : 0),$0.note) }
                XCTAssertTrue(plan.judge(take,gate:-52).passed,"Drill \(id) in key \(key)")
                XCTAssertFalse(plan.judge(Take(),gate:-52).passed)
                if [2,6,7,11,12].contains(id) {
                    take.notes=take.notes.map{ Strike($0.beat+0.23,$0.midi) }
                    XCTAssertFalse(plan.judge(take,gate:-52).passed)
                }
            }
        }
    }
    func testRestAndSwing() {
        var take = Take()
        take.notes = [Strike(0,60),Strike(4,62)]
        take.levels = [-24,-24,-24,-24,-18,-60,-60,-60]
        XCTAssertTrue(Rehearsal(4).judge(take,gate:-52).passed)
        take.levels[5] = -10
        XCTAssertFalse(Rehearsal(4).judge(take,gate:-52).passed)
        take.notes = (0..<32).map{Strike(Double($0)/2,60)}
        XCTAssertFalse(Rehearsal(3).judge(take,gate:-52).passed)
    }
    func testChorusChecks() {
        var take = Take()
        let p = Rehearsal(9)
        for i in 0..<32 {
            take.hits.insert(i);take.chords[i]=p.tones(i)
            take.notes.append(Strike(Double(i*4),60+p.chart.chord(i*4).r))
        }
        XCTAssertTrue(p.judge(take,gate:-50).passed)
        XCTAssertTrue(Rehearsal(8).judge(take,gate:-50).passed)
        take.hits.remove(1);take.notes.removeLast()
        XCTAssertFalse(p.judge(take,gate:-50).passed)
        XCTAssertFalse(Rehearsal(8).judge(take,gate:-50).passed)
        XCTAssertTrue(Rehearsal(9,rests:[31]).judge(take,gate:-50).passed)
    }
    func testResolutionsAndArc() {
        var take = Take()
        for i in [0,4,16,20] {
            let target = i%16 == 0 ? 69 : 71
            take.notes.append(Strike(Double(i+1),target-1))
            take.notes.append(Strike(Double(i+2),target))
        }
        XCTAssertTrue(Rehearsal(10).judge(take,gate:-55).passed)
        take.notes.removeLast()
        XCTAssertFalse(Rehearsal(10).judge(take,gate:-55).passed)
        take.notes = [Strike(0,62),Strike(4,67),Strike(16,62),Strike(20,67),Strike(24,64)]
        XCTAssertTrue(Rehearsal(13).judge(take,gate:-55).passed)
        take.notes.append(Strike(28,61))
        XCTAssertFalse(Rehearsal(13).judge(take,gate:-55).passed)
    }
}

extension RehearsalTests {
    func testListeningEstimates() {
        XCTAssertNil(ListeningEstimate.gate([]))
        XCTAssertNil(ListeningEstimate.gate(Array(repeating:-21,count:40)))
        XCTAssertEqual(ListeningEstimate.gate(Array(repeating:-63,count:39)+[-30]), -54)
        XCTAssertEqual(ListeningEstimate.timing([40,42,45,42,46,190]),45)
        XCTAssertNil(ListeningEstimate.timing([0,20,80,130,185]))
    }
    func testOnlyMonophonicMelody() {
        XCTAssertFalse(HeadNote.isMelody([]))
        XCTAssertFalse(HeadNote.isMelody([HeadNote(0,2,60),HeadNote(1,1,62)]))
        XCTAssertTrue(HeadNote.isMelody([HeadNote(0,1.01,60),HeadNote(1,1,62)]))
    }
    func testConfidenceNeedsDefiningTones() {
        let candidate = ChordCandidate(root:0,suffix:"7",bass:0,score:8)
        XCTAssertEqual(ChordAnalysis(notes:[48,52,55],cents:[:],candidates:[candidate]).confidence,"Partial voicing")
        XCTAssertEqual(ChordAnalysis(notes:[48,52,58],cents:[:],candidates:[candidate]).confidence,"Strong match")
    }
}
