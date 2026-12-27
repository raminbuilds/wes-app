import SwiftUI
import AppKit
import UniformTypeIdentifiers
#if canImport(MusicCore)
import MusicCore
#endif

@MainActor
final class SongBook: ObservableObject {
    @Published private(set) var charts = StandardChart.studies
    @Published private(set) var loading = true
    @Published var message: String?
    @Published private(set) var saved = Set(UserDefaults.standard.stringArray(forKey:"wesStars") ?? [])
    @Published private(set) var recent = UserDefaults.standard.stringArray(forKey:"wesRecents") ?? []
    private var loaded = false

    nonisolated static var cache: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Wes/Standards.json")
    }
    nonisolated static var previous: [URL] {
        [URL(fileURLWithPath:"/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
         Bundle.main.bundleURL.deletingLastPathComponent()].map { $0.appendingPathComponent("FretFoundry.app/Contents/Resources/Standards.json") }
    }
    nonisolated static func read(_ url: URL) throws -> [StandardChart] {
        guard let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize, size < 40_000_000 else { throw StudioError.library }
        let data = try Data(contentsOf:url)
        let items: [StandardChart]
        if let list = try? JSONDecoder().decode([StandardChart].self,from:data) { items = list }
        else { items = [try JSONDecoder().decode(StandardChart.self,from:data)] }
        let accepted = items.filter(\.valid)
        guard !accepted.isEmpty else { throw StudioError.library }
        return accepted
    }
    nonisolated static func combine(_ source: [StandardChart]) -> [StandardChart] {
        var used = Set<String>()
        return source.filter { used.insert($0.title.lowercased()).inserted }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    nonisolated static func persist(_ items: [StandardChart]) throws {
        try FileManager.default.createDirectory(at:cache.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(items).write(to:cache,options:.atomic)
    }
    func load(into player: StandardsPlayer) {
        guard !loaded else { return }
        loaded = true
        Task {
            let result = await Task.detached(priority:.userInitiated) { () -> ([StandardChart],String?) in
                if let existing = try? Self.read(Self.cache) { return (existing,nil) }
                for path in Self.previous {
                    guard let legacy = try? Self.read(path) else { continue }
                    let list = Self.combine(legacy)
                    do { try Self.persist(list); return (list,nil) }
                    catch { return (list,"Wes could only read the previous library. Keep FretFoundry installed until the library can be saved.") }
                }
                return ([],nil)
            }.value
            charts = result.0.isEmpty ? StandardChart.studies : Self.combine(result.0+StandardChart.studies)
            let last = recent.first ?? "Autumn Leaves"
            let choice = charts.first(where: { $0.title == last }) ?? charts[0]
            player.select(choice); message = result.1; loading = false
        }
    }
    func select(_ item: StandardChart, player: StandardsPlayer) {
        player.select(item)
        recent = [item.title]+recent.filter { $0 != item.title }.prefix(19)
        UserDefaults.standard.set(recent,forKey:"wesRecents")
    }
    func star(_ title: String) {
        if saved.contains(title) { saved.remove(title) } else { saved.insert(title) }
        UserDefaults.standard.set(Array(saved),forKey:"wesStars")
    }
    func importFromDisk(player: StandardsPlayer) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json,.applicationBundle]
        panel.message = "Choose your FretFoundry app or a chord library in Wes JSON format."
        guard panel.runModal() == .OK, var url = panel.url else { return }
        if url.pathExtension.lowercased() == "app" { url.appendPathComponent("Contents/Resources/Standards.json") }
        let path = url, old = charts
        loading = true
        Task {
            defer { loading = false }
            do {
                let (list,first) = try await Task.detached {
                    let incoming = try Self.read(path)
                    let all = Self.combine(incoming+old)
                    try Self.persist(all)
                    return (all,incoming[0])
                }.value
                charts = list; select(first,player:player)
                message = "Library updated. \(list.count.formatted()) charts available."
            } catch { message = StudioError.library.localizedDescription }
        }
    }
}
