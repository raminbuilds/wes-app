import SwiftUI

struct ToneHostView: View {
    @Binding var setup: Bool
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 15) {
                Eyebrow(text: "TONE3000 · T3K")
                Text("Standalone amp tones").font(.system(size: 25, weight: .semibold, design: .rounded))
                Text("Use the official TONE3000 Mac app to access your account, local tones and amp monitoring. For the lowest delay, select your interface directly in the standalone app and use its buffer settings.")
                    .foregroundStyle(Palette.muted)
                Link("Download TONE3000 for Mac", destination: URL(string: "https://www.tone3000.com/plugin/download")!)
                Button("Guitar input setup") { setup = true }.buttonStyle(ActionStyle())
                Text("Wes does not send your guitar through TONE3000. If both apps need the interface, use shared device mode where supported. Use headphones to avoid feedback.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
        }
    }
}
