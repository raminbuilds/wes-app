import XCTest
#if SWIFT_PACKAGE
import WesSampler
#endif

final class MetronomeTests:XCTestCase {
    func testSoundsAndAccents() throws {
        let m=try XCTUnwrap(wm_create());defer{wm_free(m)}
        var samples=[Float](repeating:0,count:88200)
        var signatures=Set<[Float]>()
        for voice in 0..<5 {
            wm_set(m,120,4,1,Int32(voice),0b00_01_10_11)
            wm_render(m,&samples,88200)
            let peaks=(0..<4).map { i in samples[(i*22050)..<((i+1)*22050)].map{abs($0)}.max()! }
            XCTAssertGreaterThan(peaks[0],peaks[1])
            XCTAssertGreaterThan(peaks[1],peaks[2])
            XCTAssertGreaterThan(peaks[2],0)
            XCTAssertEqual(peaks[3],0)
            XCTAssertEqual(wm_beat(m),3)
            signatures.insert(Array(samples.prefix(80)))
        }
        XCTAssertEqual(signatures.count,5)
    }
    func testSixEightAndTempoChange() throws {
        let m=try XCTUnwrap(wm_create());defer{wm_free(m)}
        var block=[Float](repeating:0,count:44100)
        wm_set(m,120,6,3,0,0xfff)
        wm_render(m,&block,44100)
        XCTAssertEqual(wm_beat(m),5)
        wm_render(m,&block,3675)
        XCTAssertEqual(wm_beat(m),0)
        wm_set(m,60,6,3,0,0xfff)
        wm_render(m,&block,7350)
        XCTAssertEqual(wm_beat(m),0)
        wm_render(m,&block,1)
        XCTAssertEqual(wm_beat(m),1)
    }
    func testFractionalTempo() throws {
        let m=try XCTUnwrap(wm_create());defer{wm_free(m)}
        var block=[Float](repeating:0,count:511)
        wm_set(m,137,7,1,0,0)
        for n in 1...7000 {
            wm_render(m,&block,511)
            XCTAssertEqual(Int(wm_beat(m)),((n*511-1)*137/(44100*60))%7)
        }
    }
}
