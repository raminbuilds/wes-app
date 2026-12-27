import SwiftUI
import AVFoundation
import AudioToolbox

struct IdeaError: LocalizedError {
    let reason:String
    init(_ reason:String) {self.reason=reason}
    var errorDescription:String? {reason}
}

// The AUHAL callback delivers the selected physical channel exactly once, before
// windowing, noise gates, pitch analysis, and any practice playback.
final class IdeaSink: @unchecked Sendable {
    private let lock = NSLock()
    private var file:ExtAudioFileRef?
    private var error:OSStatus = noErr
    private var frames:Int64 = 0
    private var peaks = [Float](repeating:0,count:128)
    private var used=0, bucket=0, width=2048
    private var rate = 0.0
    struct Result {
        let duration:Double
        let peaks:[Float]
        let status:OSStatus
    }
    func start(_ url:URL, rate:Double) throws {
        guard rate >= 8000 && rate <= 768000 else { throw IdeaError("Start a working input first.") }
        var dest = AudioStreamBasicDescription(mSampleRate:rate,mFormatID:kAudioFormatLinearPCM,
            mFormatFlags:kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket:3,mFramesPerPacket:1,mBytesPerFrame:3,mChannelsPerFrame:1,mBitsPerChannel:24,mReserved:0)
        var client = AudioStreamBasicDescription(mSampleRate:rate,mFormatID:kAudioFormatLinearPCM,
            mFormatFlags:kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket:4,mFramesPerPacket:1,mBytesPerFrame:4,mChannelsPerFrame:1,mBitsPerChannel:32,mReserved:0)
        var writer:ExtAudioFileRef?
        let status = ExtAudioFileCreateWithURL(url as CFURL,kAudioFileWAVEType,&dest,nil,0,&writer)
        guard status == noErr, let writer else {throw IdeaError("Couldn’t create a WAV file (\(status)).")}
        let setup = ExtAudioFileSetProperty(writer,kExtAudioFileProperty_ClientDataFormat,UInt32(MemoryLayout.size(ofValue:client)),&client)
        guard setup == noErr,ExtAudioFileWriteAsync(writer,0,nil) == noErr else {
            ExtAudioFileDispose(writer); throw IdeaError("Couldn’t prepare this input for recording.")
        }
        lock.lock(); defer { lock.unlock() }
        guard file == nil else { ExtAudioFileDispose(writer); throw IdeaError("Finish the other recording first.") }
        peaks = [Float](repeating:0,count:128)
        self.rate=rate; frames=0; error=noErr; used=0; bucket=0; width=2048
        file=writer
    }
    func receive(_ data:UnsafePointer<Float>,_ count:Int) {
        guard lock.try() else {return}
        defer {lock.unlock()}
        guard let file, error == noErr, count > 0 else {return}
        var list = AudioBufferList(mNumberBuffers:1,mBuffers:AudioBuffer(mNumberChannels:1,mDataByteSize:UInt32(count*4),mData:UnsafeMutableRawPointer(mutating:data)))
        error = ExtAudioFileWriteAsync(file,UInt32(count),&list)
        guard error == noErr else {return}
        frames += Int64(count)
        for i in 0..<count {
            peaks[used] = max(peaks[used],abs(data[i]))
            bucket += 1
            if bucket == width {
                bucket=0; used+=1
                if used == peaks.count {
                    for j in 0..<64 { peaks[j]=max(peaks[2*j],peaks[2*j+1]) }
                    for j in 64..<128 { peaks[j]=0 }
                    used=64; width*=2
                }
            }
        }
    }
    func finish()->Result? {
        lock.lock()
        guard let writer=file else {lock.unlock(); return nil}
        file=nil
        let duration=Double(frames)/rate, failure=error, end=used+(bucket == 0 ? 0 : 1)
        let summary=Array(peaks.prefix(end))
        lock.unlock()
        let flush=ExtAudioFileDispose(writer)
        return Result(duration:duration,peaks:summary,status:failure == noErr ? flush : failure)
    }
    deinit { _ = finish() }
}

func ideaTime(_ seconds:Double)->String {
    let n = Int(max(0,seconds))
    return String(format:"%d:%02d",n/60,n%60)
}

@MainActor final class IdeaSession:ObservableObject {
    @Published var recording=false
    @Published var waiting=false
    @Published var name=""
    @Published var started=Date()
    weak var input:GuitarInput?
    var editor:SerifTextView?
    var url:URL?
    private var opened=false
    private var anchor=0
    private var monitor:Timer?
    func start(_ view:SerifTextView, input:GuitarInput) {
        guard !recording && !waiting && view.isEditable else { return }
        view.stopPlayback()
        self.input=input; editor=view
        name="Idea " + Date().formatted(date:.abbreviated,time:.shortened)
        opened = !input.running
        waiting=true
        view.isEditable=false
        if opened {input.start()}
        if input.running { begin() }
        else if !input.message.isEmpty { view.report(input.message); stop() }
    }
    func begin() {
        guard waiting,let editor,let input,input.running else {return}
        writeTake(editor,input:input,rate:input.sampleRate)
    }
    func writeTake(_ editor:SerifTextView,input:GuitarInput,rate:Double) {
        guard !recording else {return}
        self.editor=editor; self.input=input
        anchor=editor.selectedRange().location
        do {
            let file=try editor.destination("Guitar idea.wav")
            try input.ideaSink.start(file,rate:rate)
            url=file; waiting=false; started=Date(); recording=true
            editor.isEditable=false
            input.beforeInputStops = { [weak self] in self?.stop(restoreInput:false) }
            monitor=Timer.scheduledTimer(withTimeInterval:0.4,repeats:true) { [weak self] _ in
                Task { @MainActor in
                    guard let self,let input=self.input,self.recording else {return}
                    if !input.running || !input.message.isEmpty {
                        self.editor?.report(input.message.isEmpty ? "Input stopped." : input.message)
                        self.stop()
                    }
                }
            }
        } catch { editor.report(error.localizedDescription);waiting=true;stop() }
    }
    func stop(restoreInput:Bool=true) {
        guard waiting || recording else { return }
        let wasRecording=recording
        monitor?.invalidate(); monitor=nil
        input?.beforeInputStops=nil
        let result = wasRecording ? input?.ideaSink.finish() : nil
        recording=false; waiting=false
        editor?.isEditable=true
        if opened && restoreInput { input?.stop() }
        opened=false
        defer { url=nil; editor=nil; input=nil }
        guard let result,let url,let editor else {return}
        guard result.duration > 0 else {
            editor.report("No audio reached the recorder. Check the selected input and try again.")
            return
        }
        let title=name.trimmingCharacters(in:.whitespacesAndNewlines)
        let item=NoteMedia(url:url,kind:.idea,title:title.isEmpty ? "Guitar idea" : title,duration:result.duration,peaks:result.peaks)
        editor.insert(items:[item],at:NSRange(location:min(anchor,editor.string.utf16.count),length:0))
        if result.status != noErr {editor.report("Recording interrupted (\(result.status)). Check the saved portion.")}
        else if result.peaks.max() ?? 0 < 0.0001 {editor.report("Very little signal was recorded. Check the input channel and gain.")}
    }
}

struct IdeaBar:View {
    @ObservedObject var session:IdeaSession
    @ObservedObject var input:GuitarInput
    let tools:TypeTools
    @Binding var setup:Bool
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:10) {
                if session.recording {
                    Circle().fill(Color.red).frame(width:9,height:9)
                    Text(session.started,style:.timer).font(.code(13)).frame(width:60)
                    TextField("Idea name",text:$session.name).textFieldStyle(.plain).onSubmit{session.stop()}
                    Button("Stop & save"){session.stop()}.buttonStyle(ActionStyle(prominent:true))
                } else if session.waiting {
                    ProgressView().controlSize(.small)
                    Text("Waiting for input…")
                    Spacer()
                    Button("Cancel"){session.stop()}
                } else {
                    Button {tools.manuscript?.chooseFiles()} label:{Label("Attach",systemImage:"paperclip")}.buttonStyle(ActionStyle())
                    Button { if let v=tools.manuscript { session.start(v,input:input) } } label:{
                        Label("Record idea",systemImage:"record.circle")
                    }.buttonStyle(ActionStyle(prominent:true))
                    Spacer(minLength:0)
                    Button { setup=true } label: {
                        Text("\(input.selectedDevice?.name ?? "Input") · \(input.channel+1)").lineLimit(1).truncationMode(.middle)
                            .font(.caption).foregroundStyle(Palette.muted)
                    }.buttonStyle(.plain).help("Select device and channel")
                }
            }
            if session.recording { Meter(level:input.level) }
        }.padding(.vertical,9)
        .onChange(of:input.running) { if $0 && session.waiting {session.begin()} }
        .onChange(of:input.message) { if session.waiting && !$0.isEmpty {session.editor?.report($0);session.stop()} }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in session.stop()}
        .onDisappear { session.stop() }
    }
}
