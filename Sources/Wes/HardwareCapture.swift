import Foundation
import AudioToolbox
import CoreAudio

private struct AudioFailure: LocalizedError {
    let operation: String
    let status: OSStatus
    var errorDescription: String? { "\(operation) (Core Audio \(status))" }
}

private func checkAudio(_ status: OSStatus, _ operation: String) throws {
    if status != noErr { throw AudioFailure(operation: operation, status: status) }
}

// AUHAL reads the selected physical device directly. Each hardware channel has
// its own float buffer, so input 2 remains input 2 on multichannel interfaces.
final class HardwareCapture {
    let sampleRate: Double
    private var unit: AudioUnit?
    private let channel: Int
    private let count: Int
    private let capacity = 16384
    private let chunkSize = 8192
    private var hopSize: Int { max(512, Int(sampleRate * 0.04)) }
    private var writeIndex = 0
    private var sinceHop = 0
    private let buffers: UnsafeMutableAudioBufferListPointer
    private let listMemory: UnsafeMutableRawPointer
    private var storage: [UnsafeMutablePointer<Float>] = []
    private let chunk: UnsafeMutablePointer<Float>
    private var filled = 0
    private let onChunk: ([Float], Double) -> Void
    private let onFrames: (UnsafePointer<Float>, Int) -> Void
    private let deviceID: AudioDeviceID
    private let onLevels: ([Double]) -> Void
    private let onError: (OSStatus) -> Void
    private var lastRenderError: OSStatus = noErr
    private var sums: [Double] = []
    private var levelFrames = 0
    private var started = false

    init(device: AudioDeviceID, channel: Int, onFrames: @escaping (UnsafePointer<Float>, Int) -> Void,
         onLevels: @escaping ([Double]) -> Void, onError: @escaping (OSStatus) -> Void = { _ in }, onChunk: @escaping ([Float], Double) -> Void) throws {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var bytes: UInt32 = 0
        try checkAudio(AudioObjectGetPropertyDataSize(device, &address, 0, nil, &bytes), "Read input channels")
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(bytes), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        try checkAudio(AudioObjectGetPropertyData(device, &address, 0, nil, &bytes, raw), "Read input channels")
        let hardware = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        let channelCount = hardware.reduce(0) { $0 + Int($1.mNumberChannels) }
        guard channelCount > 0, channelCount <= 128, channel >= 0, channel < channelCount else {
            throw AudioFailure(operation: "Invalid input channel", status: kAudio_ParamError)
        }
        var rate = 0.0
        var rateAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var rateSize = UInt32(MemoryLayout<Double>.size)
        try checkAudio(AudioObjectGetPropertyData(device, &rateAddress, 0, nil, &rateSize, &rate), "Read sample rate")
        guard rate >= 8000 else { throw AudioFailure(operation: "Unsupported sample rate", status: kAudio_ParamError) }
        sampleRate = rate
        self.channel = channel
        count = channelCount
        self.onChunk = onChunk
        self.onFrames = onFrames
        self.onLevels = onLevels
        self.onError = onError
        self.deviceID = device
        sums = Array(repeating: 0, count: channelCount)
        let listBytes = MemoryLayout<AudioBufferList>.size + (channelCount-1) * MemoryLayout<AudioBuffer>.stride
        listMemory = .allocate(byteCount: listBytes, alignment: MemoryLayout<AudioBufferList>.alignment)
        let pointer = listMemory.bindMemory(to: AudioBufferList.self, capacity: 1)
        pointer.pointee.mNumberBuffers = UInt32(channelCount)
        buffers = UnsafeMutableAudioBufferListPointer(pointer)
        chunk = .allocate(capacity: 8192)
        for i in 0..<channelCount {
            let data = UnsafeMutablePointer<Float>.allocate(capacity: 16384)
            storage.append(data)
            buffers[i] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(16384 * MemoryLayout<Float>.size), mData: UnsafeMutableRawPointer(data))
        }
    }

    func start() throws {
        var desc = AudioComponentDescription(componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &desc) else {
            throw AudioFailure(operation: "Find hardware input", status: kAudio_ParamError)
        }
        var created: AudioUnit?
        try checkAudio(AudioComponentInstanceNew(component, &created), "Create hardware input")
        guard let created else { throw AudioFailure(operation: "Create hardware input", status: kAudio_ParamError) }
        unit = created
        do {
            var enable: UInt32 = 1
            var disable: UInt32 = 0
            let uintSize = UInt32(MemoryLayout<UInt32>.size)
            try checkAudio(AudioUnitSetProperty(created, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &enable, uintSize), "Enable input")
            try checkAudio(AudioUnitSetProperty(created, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, &disable, uintSize), "Disable output")
            // The device is passed separately so the selected physical device is explicit.
            var selectedDevice = deviceID
            try checkAudio(AudioUnitSetProperty(created, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &selectedDevice, UInt32(MemoryLayout<AudioDeviceID>.size)), "Select device")
            var format = AudioStreamBasicDescription(mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
                mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
                mChannelsPerFrame: UInt32(count), mBitsPerChannel: 32, mReserved: 0)
            try checkAudio(AudioUnitSetProperty(created, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, &format, UInt32(MemoryLayout<AudioStreamBasicDescription>.size)), "Set input format")
            var callback = AURenderCallbackStruct(inputProc: hardwareInputCallback, inputProcRefCon: Unmanaged.passUnretained(self).toOpaque())
            try checkAudio(AudioUnitSetProperty(created, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0, &callback, UInt32(MemoryLayout<AURenderCallbackStruct>.size)), "Set input callback")
            var maxFrames = UInt32(capacity)
            try checkAudio(AudioUnitSetProperty(created, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &maxFrames, uintSize), "Set buffer size")
            try checkAudio(AudioUnitInitialize(created), "Initialize input")
            try checkAudio(AudioOutputUnitStart(created), "Start input")
            started = true
        } catch { stop(); throw error }
    }

    fileprivate func render(_ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>,
        _ time: UnsafePointer<AudioTimeStamp>, _ frames: UInt32) -> OSStatus {
        guard let unit, frames <= capacity else { return kAudio_ParamError }
        for i in 0..<count { buffers[i].mDataByteSize = frames * 4 }
        let status = AudioUnitRender(unit, flags, time, 1, frames, buffers.unsafeMutablePointer)
        guard status == noErr else {
            if status != lastRenderError { lastRenderError = status; onError(status) }
            return status
        }
        lastRenderError = noErr
        for c in 0..<count {
            let data = storage[c]
            var sum = 0.0
            for i in 0..<Int(frames) { let v = Double(data[i]); sum += v*v }
            sums[c] += sum
        }
        levelFrames += Int(frames)
        if Double(levelFrames) >= sampleRate * 0.04 {
            let levels = sums.map { max(-80, 10 * log10(max(1e-8, $0 / Double(levelFrames)))) }
            onLevels(levels)
            for c in 0..<count { sums[c] = 0 }
            levelFrames = 0
        }
        let source = storage[channel]
        onFrames(UnsafePointer(source), Int(frames))
        // Overlapping windows keep the display responsive while retaining enough
        // history for low guitar notes and polyphonic analysis.
        let hop = hopSize
        for i in 0..<Int(frames) {
            chunk[writeIndex] = source[i]
            writeIndex = (writeIndex + 1) % chunkSize
            filled = min(chunkSize, filled + 1)
            sinceHop += 1
            if filled == chunkSize && sinceHop >= hop {
                var copy = [Float]()
                copy.reserveCapacity(chunkSize)
                copy.append(contentsOf: UnsafeBufferPointer(start: chunk.advanced(by: writeIndex), count: chunkSize-writeIndex))
                if writeIndex > 0 { copy.append(contentsOf: UnsafeBufferPointer(start: chunk, count: writeIndex)) }
                onChunk(copy, sampleRate)
                sinceHop = 0
            }
        }
        return noErr
    }
    func stop() {
        if let unit {
            if started { AudioOutputUnitStop(unit) }
            AudioUnitUninitialize(unit)
            AudioComponentInstanceDispose(unit)
        }
        unit = nil
        started = false
    }
    deinit {
        stop()
        for p in storage { p.deallocate() }
        chunk.deallocate()
        listMemory.deallocate()
    }
}

private let hardwareInputCallback: AURenderCallback = { ref, flags, time, _, frames, _ in
    return Unmanaged<HardwareCapture>.fromOpaque(ref).takeUnretainedValue().render(flags, time, frames)
}
