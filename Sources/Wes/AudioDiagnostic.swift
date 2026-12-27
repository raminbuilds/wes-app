import Foundation
import AVFoundation

// Optional command-line check. It never requests microphone permission or saves audio.
@MainActor
enum AudioDiagnostic {
    static func runIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--audio-check") else { return }
        let name = args.indices.contains(index+1) ? args[index+1] : "Scarlett"
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            print("Audio check skipped. Open Wes and grant microphone access first.")
            fflush(stdout)
            exit(2)
        }
        guard let device = InputDevice.available().first(where: { $0.name.localizedCaseInsensitiveContains(name) }) else {
            print("No matching input device: \(name)")
            fflush(stdout)
            exit(3)
        }
        do {
            let state = DiagnosticLevels()
            let capture = try HardwareCapture(device: device.id, channel: 0, onFrames: { _, _ in },
                onLevels: { state.update($0) }, onChunk: { _, _ in })
            try capture.start()
            print("Checking \(device.name), \(device.channels) channels at \(Int(capture.sampleRate)) Hz for 3 seconds.")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now()+3) {
                capture.stop()
                print(state.summary())
                fflush(stdout)
                exit(0)
            }
        } catch {
            print(error.localizedDescription)
            fflush(stdout)
            exit(4)
        }
    }
}

private final class DiagnosticLevels: @unchecked Sendable {
    private let lock = NSLock()
    private var peaks: [Double] = []
    private var frames = 0
    func update(_ levels: [Double]) {
        lock.lock(); defer { lock.unlock() }
        if peaks.count != levels.count { peaks = levels }
        else { peaks = zip(peaks, levels).map(max) }
        frames += 1
    }
    func summary() -> String {
        lock.lock(); defer { lock.unlock() }
        return frames == 0 ? "No input frames received." :
            "Received \(frames) meter updates. Peak RMS per channel: " +
            peaks.enumerated().map { String(format: "Input %d %.1f dBFS", $0.offset+1, $0.element) }.joined(separator: ", ")
    }
}
