import XCTest
#if SWIFT_PACKAGE
@testable import MusicCore
#endif

final class MusicTests: XCTestCase {
    func testPitchNamesAndCents() throws {
        XCTAssertEqual(Music.name(40), "E2")
        XCTAssertEqual(Music.name(69), "A4")
        XCTAssertEqual(Music.name(60, octave: false), "C")
        let pitch = try XCTUnwrap(Music.pitch(440 * pow(2, 17.0 / 1200)))
        XCTAssertEqual(pitch.midi, 69)
        XCTAssertEqual(pitch.cents, 17, accuracy: 0.001)
        XCTAssertNil(Music.pitch(0))
        XCTAssertEqual(Music.frequency(69, reference: 442), 442)
    }
    func testGuitarTuningsAndChords() {
        XCTAssertTrue(GuitarTuning.all.allSatisfy { $0.notes.count == 6 })
        XCTAssertEqual(GuitarTuning.all[0].notes, [40,45,50,55,59,64])
        XCTAssertEqual(Set(Chord.all.map(\.id)).count, Chord.all.count)
        for chord in Chord.all {
            XCTAssertEqual(chord.frets.count, 6)
            XCTAssertEqual(chord.fingers.count, 6)
            XCTAssertTrue(chord.frets.allSatisfy { (-1...4).contains($0) })
            XCTAssertGreaterThanOrEqual(chord.midiNotes.count, 3)
        }
        XCTAssertEqual(Chord.all.first?.midiNotes, [48,52,55,60,64])
    }
    func testDetectorAcrossGuitarRange() throws {
        for rate in [44100.0, 48000.0, 96000.0] {
            for midi in [38,40,45,50,55,59,64,69,76] {
                let frequency = Music.frequency(midi)
                let samples = (0..<8192).map { i -> Float in
                    let phase = 2 * Double.pi * frequency * Double(i) / rate
                    return Float(0.35 * sin(phase) + 0.14 * sin(2*phase) + 0.06 * sin(3*phase))
                }
                let found = try XCTUnwrap(PitchDetector.detect(samples, sampleRate: rate), "Missing MIDI \(midi) at \(rate)")
                XCTAssertLessThan(abs(1200 * log2(found / frequency)), 8, "MIDI \(midi) at \(rate)")
            }
        }
        XCTAssertNil(PitchDetector.detect(Array(repeating: 0, count: 8192), sampleRate: 48000))
    }
    func testMovableJazzVoicings() {
        let tuning = GuitarTuning.all[0].notes
        for root in 0..<12 {
            for quality in JazzQuality.allCases {
                for bass in 0...1 {
                    let shapes = JazzVoicings.shapes(root: root, quality: quality, bassString: bass)
                    XCTAssertFalse(shapes.isEmpty, "Missing \(root) \(quality) bass \(bass)")
                    let shells = JazzVoicings.shapes(root: root, quality: quality, bassString: bass, shell: true)
                    XCTAssertFalse(shells.isEmpty, "Missing shell \(root) \(quality) bass \(bass)")
                    XCTAssertTrue(shells.allSatisfy { $0.notes.count == Set(quality.required.map { ($0+root)%12 }).count })
                    for shape in shapes {
                        XCTAssertTrue(shape.frets.allSatisfy { $0 == -1 || $0 > 0 })
                        XCTAssertEqual((tuning[bass] + shape.frets[bass]) % 12, root)
                        let pcs = Set(shape.notes.map { $0 % 12 })
                        XCTAssertTrue(Set(quality.required.map { (root+$0)%12 }).isSubset(of: pcs))
                        XCTAssertTrue(shape.frets.allSatisfy { $0 < 0 || $0 <= shape.firstFret + 4 })
                    }
                }
            }
        }
    }
    func testJazzForm() {
        XCTAssertEqual(JazzProgression.blues.bars.count, 12)
        XCTAssertEqual(JazzProgression.form.bars.count, 32)
        XCTAssertEqual(BebopStudy.all.count, 4)
        XCTAssertTrue(BebopStudy.all.allSatisfy { $0.bars.count == 3 && $0.bars.allSatisfy { $0.count == 8 } })
    }
    func testQuietGuitarSignal() throws {
        let rate = 48000.0
        let frequency = Music.frequency(45)
        let signal = (0..<8192).map { Float(0.001 * sin(2 * .pi * frequency * Double($0) / rate)) }
        let detected = try XCTUnwrap(PitchDetector.detect(signal, sampleRate: rate))
        XCTAssertLessThan(abs(1200 * log2(detected / frequency)), 8)
    }
}

extension MusicTests {
    private func chordSignal(_ notes: [Int], rate: Double = 48000, harmonics: Bool = false) -> [Float] {
        (0..<8192).map { i in
            var value = 0.0
            for note in notes {
                let phase = 2 * Double.pi * Music.frequency(note) * Double(i) / rate
                value += 0.14 * sin(phase)
                if harmonics { value += 0.035 * sin(2*phase) + 0.015 * sin(3*phase) }
            }
            return Float(value)
        }
    }
    func testPolyphonicExtendedChordAndInversion() throws {
        let root = try XCTUnwrap(ChordDetector.detect(chordSignal([47,51,57,68], harmonics: true), sampleRate: 48000))
        XCTAssertEqual(root.candidates.first?.name, "B13", "\(root)")
        XCTAssertEqual(root.notes, [47,51,57,68])
        let inversion = try XCTUnwrap(ChordDetector.detect(chordSignal([51,57,59,68]), sampleRate: 48000))
        XCTAssertEqual(inversion.candidates.first?.name, "B13/D♯", "\(inversion)")
        XCTAssertNil(ChordDetector.detect(Array(repeating: 0, count: 8192), sampleRate: 48000))
    }
    func testBasicPolyphonicQualities() throws {
        for (notes, name) in [([48,52,55], "C"), ([50,53,57,60], "Dm7"), ([43,47,50,53], "G7")] {
            let result = try XCTUnwrap(ChordDetector.detect(chordSignal(notes, harmonics: true), sampleRate: 48000))
            XCTAssertEqual(result.candidates.first?.name, name, "\(result)")
        }
    }
}

extension MusicTests {
    func testChordSpellingAndAlteredThirteenth() throws {
        XCTAssertEqual(Music.chordToneName(root: 11, semitones: 4), "D♯")
        XCTAssertEqual(Music.chordToneName(root: 11, semitones: 20), "G")
        XCTAssertEqual(Music.chordToneName(root: 0, semitones: 15), "D♯")
        let result = try XCTUnwrap(ChordDetector.detect(chordSignal([48,52,58,68]), sampleRate: 48000))
        XCTAssertEqual(result.candidates.first?.name, "C7♭13", "\(result)")
    }
}
