import Foundation
import AppKit
import ImageIO
import iTunesLibrary

/// One song in the library.
struct LibTrack: Identifiable, Hashable, Sendable {
    let id: String          // Music's 16-digit hex persistent ID
    let title: String
    let artist: String
    let album: String
    let lastPlayed: Date?
    /// Place in the playing playlist (songs coming up only).
    var position: Int?
}

/// A playlist, an artist or an album: a titled group of songs.
struct LibCollection: Identifiable, Hashable, Sendable {

    enum Kind: Sendable { case playlist, favourites, artist, album }

    let id: String
    let kind: Kind
    let title: String
    let subtitle: String
    let trackIDs: [String]
    /// A song whose artwork stands in as the cover.
    let coverTrackID: String?
}

/// Your Apple Music library, read straight from Music's own library
/// (the `iTunesLibrary` framework) — what Music shows is what's here,
/// with its artwork, and nothing is copied or stored by ARC.
///
/// Playing goes through Music's scripting interface (the same Automation
/// permission the Music controls already use).
///
/// What Music doesn't expose to other apps — its real "Up Next" queue and
/// which playlists you've pinned — isn't here. "Up next" is the rest of
/// the playlist that's playing now.
@MainActor
final class MusicLibrary: ObservableObject {

    enum Phase: Equatable {
        case idle
        case loading
        case ready
        case musicNotRunning
        case notAuthorized
        case failed
    }

    @Published private(set) var phase: Phase = .idle

    @Published private(set) var playlists: [LibCollection] = []
    @Published private(set) var artists: [LibCollection] = []
    @Published private(set) var albums: [LibCollection] = []
    @Published private(set) var recent: [LibTrack] = []
    @Published private(set) var upNext: [LibTrack] = []
    @Published private(set) var playingFrom: String?

    /// Every song, by ID — for resolving a collection's songs.
    private(set) var tracks: [String: LibTrack] = [:]

    private static let bundleID = "com.apple.Music"

    private var isMusicRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == Self.bundleID }
    }

    // MARK: - The library (read on its own queue)

    private final class Store: @unchecked Sendable {

        let queue = DispatchQueue(label: "arc.music.library", qos: .userInitiated)

        var library: ITLibrary?
        var items: [String: ITLibMediaItem] = [:]
    }

    private struct Snapshot: Sendable {
        var tracks: [String: LibTrack]
        var playlists: [LibCollection]
        var artists: [LibCollection]
        var albums: [LibCollection]
        var recent: [LibTrack]
    }

    private let store = Store()
    private let thumbnails = NSCache<NSString, NSImage>()

    // MARK: - Loading

    func load() async {

        // Reading needs no running Music, but playing does — the page
        // tells you when it's closed, after showing what it can.
        if phase == .idle { phase = .loading }

        let store = self.store

        let snapshot: Snapshot? = await withCheckedContinuation { continuation in

            store.queue.async {

                do {
                    if let library = store.library {
                        _ = library.reloadData()
                    } else {
                        store.library = try ITLibrary(apiVersion: "1.1")
                    }
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                continuation.resume(returning: Self.snapshot(store))
            }
        }

        guard let snapshot else {
            phase = .failed
            return
        }

        tracks = snapshot.tracks
        playlists = snapshot.playlists
        artists = snapshot.artists
        albums = snapshot.albums
        recent = snapshot.recent

        phase = .ready

        if isMusicRunning { await loadUpNext() }
    }

    private static func hex(_ id: NSNumber) -> String {
        String(format: "%016llX", id.uint64Value)
    }

    /// Builds every list from the library. Runs on the library's queue.
    private static func snapshot(_ store: Store) -> Snapshot? {

        guard let library = store.library else { return nil }

        var tracks: [String: LibTrack] = [:]
        var items: [String: ITLibMediaItem] = [:]

        for item in library.allMediaItems where item.mediaKind == .kindSong {

            let id = hex(item.persistentID)

            tracks[id] = LibTrack(
                id: id,
                title: item.title,
                artist: item.artist?.name ?? "",
                album: item.album.title ?? "",
                lastPlayed: item.lastPlayedDate,
                position: nil
            )

            items[id] = item
        }

        store.items = items

        // Playlists: yours, with Favourite Songs first.
        var playlists: [LibCollection] = []

        for playlist in library.allPlaylists
        where !playlist.isMaster
            && playlist.distinguishedKind == .kindNone
            && playlist.kind != .folder
        {
            let ids = playlist.items.map { hex($0.persistentID) }.filter { tracks[$0] != nil }

            guard !ids.isEmpty else { continue }

            let isFavourites = ["favourite songs", "favorite songs"].contains(playlist.name.lowercased())

            playlists.append(LibCollection(
                id: hex(playlist.persistentID),
                kind: isFavourites ? .favourites : .playlist,
                title: playlist.name,
                subtitle: ids.count == 1 ? "1 song" : "\(ids.count) songs",
                trackIDs: ids,
                coverTrackID: ids.first
            ))
        }

        playlists.sort {
            if ($0.kind == .favourites) != ($1.kind == .favourites) { return $0.kind == .favourites }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }

        // Artists and albums, grouped from the songs.
        var byArtist: [String: [LibTrack]] = [:]
        var byAlbum: [String: [LibTrack]] = [:]

        for track in tracks.values {
            if !track.artist.isEmpty { byArtist[track.artist, default: []].append(track) }
            if !track.album.isEmpty { byAlbum["\(track.album)|\(track.artist)", default: []].append(track) }
        }

        func ordered(_ list: [LibTrack]) -> [LibTrack] {
            list.sorted { (items[$0.id]?.trackNumber ?? 0) < (items[$1.id]?.trackNumber ?? 0) }
        }

        let artists = byArtist.map { name, list in
            let sorted = ordered(list)
            return LibCollection(
                id: "artist-\(name)", kind: .artist, title: name,
                subtitle: list.count == 1 ? "1 song" : "\(list.count) songs",
                trackIDs: sorted.map(\.id), coverTrackID: sorted.first?.id
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        let albums = byAlbum.values.map { list -> LibCollection in
            let sorted = ordered(list)
            let first = sorted[0]
            return LibCollection(
                id: "album-\(first.album)|\(first.artist)", kind: .album, title: first.album,
                subtitle: first.artist, trackIDs: sorted.map(\.id), coverTrackID: first.id
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        let recent = tracks.values
            .filter { $0.lastPlayed != nil }
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
            .prefix(60)

        return Snapshot(
            tracks: tracks,
            playlists: playlists,
            artists: artists,
            albums: albums,
            recent: Array(recent)
        )
    }

    func tracks(in collection: LibCollection) -> [LibTrack] {
        collection.trackIDs.compactMap { tracks[$0] }
    }

    /// Songs whose title, artist or album contains `query`.
    func search(_ query: String) -> [LibTrack] {

        let needle = query.trimmingCharacters(in: .whitespaces)

        guard needle.count >= 2 else { return [] }

        return Array(
            tracks.values
                .filter {
                    $0.title.localizedCaseInsensitiveContains(needle)
                        || $0.artist.localizedCaseInsensitiveContains(needle)
                        || $0.album.localizedCaseInsensitiveContains(needle)
                }
                .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
                .prefix(60)
        )
    }

    // MARK: - Artwork

    /// A small cover, from the library's own artwork.
    func thumbnail(forTrack id: String?) async -> NSImage? {

        guard let id else { return nil }

        if let cached = thumbnails.object(forKey: id as NSString) { return cached }

        let store = self.store

        let image: NSImage? = await withCheckedContinuation { continuation in

            store.queue.async {

                guard
                    let data = store.items[id]?.artwork?.imageData,
                    let source = CGImageSourceCreateWithData(data as CFData, nil),
                    let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceThumbnailMaxPixelSize: 144
                    ] as CFDictionary)
                else {
                    continuation.resume(returning: nil)
                    return
                }

                continuation.resume(returning: NSImage(cgImage: cg, size: NSSize(width: 72, height: 72)))
            }
        }

        if let image { thumbnails.setObject(image, forKey: id as NSString) }

        return image
    }

    // MARK: - Up next (the rest of the playing playlist)

    func loadUpNext() async {

        guard isMusicRunning else { return }

        let result = await Self.run("""
        tell application "Music"
            try
                if player state is stopped then return ""
                set pl to current playlist
                set i to index of current track
                set total to count of tracks of pl
                set out to (name of pl) & linefeed
                set lastIndex to i + 40
                if lastIndex > total then set lastIndex to total
                repeat with k from (i + 1) to lastIndex
                    set t to track k of pl
                    set out to out & k & "||" & (persistent ID of t) & "||" & (name of t) & "||" & (artist of t) & linefeed
                end repeat
                return out
            on error
                return ""
            end try
        end tell
        """)

        switch result {

        case .success(let text):

            var lines = text.split(separator: "\n").map(String.init)

            playingFrom = lines.isEmpty ? nil : lines.removeFirst()

            upNext = lines.compactMap { line in
                let parts = line.components(separatedBy: "||")
                guard parts.count >= 4, let position = Int(parts[0]) else { return nil }
                return LibTrack(id: parts[1], title: parts[2], artist: parts[3], album: "", lastPlayed: nil, position: position)
            }

        case .notAuthorized:
            phase = .notAuthorized

        case .failure:
            break
        }
    }

    // MARK: - Playing

    func play(_ collection: LibCollection) {

        switch collection.kind {

        case .playlist, .favourites:
            runAndRefresh("""
            tell application "Music"
                play (first user playlist whose persistent ID is "\(Self.clean(collection.id))")
            end tell
            """)

        case .artist, .album:
            if let first = collection.trackIDs.first { playTrack(id: first, inPlaylist: nil) }
        }
    }

    /// Plays one song — inside its playlist, so the playlist carries on.
    func play(_ track: LibTrack, in collection: LibCollection?) {

        if let position = upNextPosition[track.id] {
            runAndRefresh("tell application \"Music\" to play track \(position) of current playlist")
            return
        }

        let playlistID = collection.flatMap { $0.kind == .playlist || $0.kind == .favourites ? $0.id : nil }

        playTrack(id: track.id, inPlaylist: playlistID)
    }

    private func playTrack(id: String, inPlaylist playlistID: String?) {

        if let playlistID {
            runAndRefresh("""
            tell application "Music"
                set pl to first user playlist whose persistent ID is "\(Self.clean(playlistID))"
                play (first track of pl whose persistent ID is "\(Self.clean(id))")
            end tell
            """)
        } else {
            runAndRefresh("""
            tell application "Music"
                play (first track of library playlist 1 whose persistent ID is "\(Self.clean(id))")
            end tell
            """)
        }
    }

    func openMusic() {

        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        }
    }

    private func runAndRefresh(_ script: String) {

        Task {
            _ = await Self.run(script)
            await loadUpNext()
        }
    }

    /// IDs are hex; anything else never reaches a script.
    private static func clean(_ id: String) -> String {
        id.filter { $0.isHexDigit }
    }

    /// Where each "up next" song sits in the playing playlist.
    private var upNextPosition: [String: Int] {
        Dictionary(uniqueKeysWithValues: upNext.compactMap { track in
            track.position.map { (track.id, $0) }
        })
    }

    // MARK: - Scripting

    private enum Outcome {
        case success(String)
        case notAuthorized
        case failure
    }

    private static func run(_ script: String) async -> Outcome {

        await withCheckedContinuation { continuation in

            DispatchQueue.global(qos: .userInitiated).async {

                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", script]

                let out = Pipe()
                let err = Pipe()
                process.standardOutput = out
                process.standardError = err

                do { try process.run() } catch {
                    continuation.resume(returning: .failure)
                    return
                }

                let data = out.fileHandleForReading.readDataToEndOfFile()
                let errorData = err.fileHandleForReading.readDataToEndOfFile()

                process.waitUntilExit()

                guard process.terminationStatus == 0 else {

                    let message = String(data: errorData, encoding: .utf8) ?? ""

                    continuation.resume(
                        returning: message.contains("-1743") ? .notAuthorized : .failure
                    )
                    return
                }

                continuation.resume(
                    returning: .success(String(data: data, encoding: .utf8) ?? "")
                )
            }
        }
    }
}
