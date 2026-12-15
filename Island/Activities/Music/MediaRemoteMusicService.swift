import Foundation
import AppKit
import Combine

final class MediaRemoteMusicService:
    NSObject,
    MusicService {

    // MARK: - Publisher

    private let stateSubject =
        CurrentValueSubject<
            MusicPlaybackState?,
            Never
        >(nil)

    var playbackStatePublisher:
        AnyPublisher<
            MusicPlaybackState?,
            Never
        > {

        stateSubject
            .eraseToAnyPublisher()
    }

    // MARK: - Adapter Process

    private var process:
        Process?

    private var outputPipe:
        Pipe?

    private var isRunning =
        false

    // MARK: - Paths

    private var adapterScriptPath:
        String {

        guard let path =
            Bundle.main.path(
                forResource:
                    "mediaremote-adapter",

                ofType:
                    "pl"
            )
        else {

            debugLog("mediaremote-adapter.pl was not found in the app bundle.")

            return ""
        }

        return path
    }

    private var frameworkPath:
        String {

        guard let path =
            Bundle.main.path(
                forResource:
                    "MediaRemoteAdapter",

                ofType:
                    "framework"
            )
        else {

            debugLog("MediaRemoteAdapter.framework was not found in the app bundle.")

            return ""
        }

        return path
    }

    /// Time of the last successfully-parsed adapter event that was
    /// actually applied to `currentState`.
    ///
    /// Added to fix a play/pause desync: MediaRemote's private stream
    /// can occasionally deliver an event LATE (e.g. right after you
    /// pause in Apple Music directly). If that late "still playing"
    /// message arrives after we've already applied a newer, correct
    /// "paused" message, it silently clobbers the display back to the
    /// wrong state. Each payload carries its own `timestamp`, so we
    /// use it to drop out-of-order messages instead of trusting
    /// arrival order.
    private var lastAppliedEventDate:
        Date?

    /// A handful of known timestamp shapes the adapter might emit for
    /// the (non-`--micros`) `timestamp` field. We don't control the
    /// compiled framework's exact format, so we try each in turn and
    /// simply skip the staleness check if none match — never block a
    /// real update just because we couldn't parse its time.
    private static let adapterTimestampFormatters:
        [DateFormatter] = {

        let cocoaStyle =
            DateFormatter()
        cocoaStyle.dateFormat =
            "yyyy-MM-dd HH:mm:ss Z"
        cocoaStyle.locale =
            Locale(identifier: "en_US_POSIX")

        let cocoaStyleFractional =
            DateFormatter()
        cocoaStyleFractional.dateFormat =
            "yyyy-MM-dd HH:mm:ss.SSS Z"
        cocoaStyleFractional.locale =
            Locale(identifier: "en_US_POSIX")

        return [
            cocoaStyleFractional,
            cocoaStyle
        ]
    }()

    private static let adapterISO8601Formatter:
        ISO8601DateFormatter = {

        let formatter =
            ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]
        return formatter
    }()

    private func parseAdapterTimestamp(
        _ raw: String?
    ) -> Date? {

        guard
            let raw,
            !raw.isEmpty
        else {
            return nil
        }

        if let date =
            Self.adapterISO8601Formatter.date(from: raw) {
            return date
        }

        for formatter in Self.adapterTimestampFormatters {

            if let date = formatter.date(from: raw) {
                return date
            }
        }

        return nil
    }

    // MARK: - Playback State


    /// Current supported music state shown by the island.
    private var currentState:
        MusicPlaybackState?

    /// Last supported Apple Music / Spotify state.
    ///
    /// IMPORTANT:
    /// This survives while YouTube/Safari temporarily takes over
    /// Now Playing, so playback commands still know which music app
    /// they belong to.
    private var lastSupportedState:
        MusicPlaybackState?

    /// What MediaRemote currently reports as Now Playing.
    private var currentNowPlayingBundleIdentifier:
        String?

    /// Whether a real competing media source is currently hiding
    /// the music island.
    private var isCompetingMedia =
        false

    /// Last reported position.
    private var baseElapsed:
        TimeInterval = 0

    /// Time at which baseElapsed was received.
    private var baseTimestamp:
        Date = .now

    /// Playback rate.
    private var playbackRate:
        Double = 0

    /// Smooth local progress timer.
    private var progressTimer:
        Timer?

    // MARK: - Unsupported Media

    /// Anything shorter than this is treated as a transient sound
    /// rather than meaningful media.
    ///
    /// Example:
    /// WhatsApp notification = ~2 sec → ignored.
    /// YouTube video = several minutes → hides island.
    private let unsupportedMediaMinimumDuration:
        TimeInterval = 10

    // MARK: - Start

    /// Every tick publishes a new `MusicPlaybackState`, which re-renders
    /// the music view. 10×/s (the old 0.1s) was pure overhead — the
    /// progress bar is a couple of hundred points wide for a multi-minute
    /// track, so a 0.25s step moves it by well under a point.
    private static let progressTickInterval: TimeInterval = 0.25

    func start() {

        guard
            !isRunning
        else {
            return
        }

        isRunning =
            true

        startAdapter()
        startDirectDetection()

        progressTimer =
            Timer.scheduledTimer(
                withTimeInterval:
                    Self.progressTickInterval,

                repeats:
                    true
            ) { [weak self] _ in

                self?.advanceProgress()
            }
    }

    // MARK: - Stop

    func stop() {

        isRunning =
            false

        progressTimer?.invalidate()

        progressTimer =
            nil
        directTimer?.invalidate()
        directTimer = nil

        process?.terminate()

        process =
            nil

        outputPipe =
            nil

        currentState =
            nil

        lastSupportedState =
            nil

        currentNowPlayingBundleIdentifier =
            nil

        isCompetingMedia =
            false

        baseElapsed =
            0

        baseTimestamp =
            .now

        playbackRate =
            0

        lastAppliedEventDate =
            nil

        stateSubject.send(
            nil
        )
    }

    deinit {

        stop()
    }

    // MARK: - Direct detection (safety net)

    /// MediaRemote only ever tells us about ONE "now playing" app. When
    /// something else holds that slot — a browser tab, a call, a video
    /// that's paused but not released — Music or Spotify can be playing
    /// and never be reported. So, every few seconds, if Music or Spotify
    /// is open and we aren't already showing it playing, ask it directly.
    private var directTimer: Timer?
    private var directCheckInFlight = false

    private func startDirectDetection() {

        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPlayersDirectly() }
        }

        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        directTimer = timer
    }

    private func checkPlayersDirectly() {

        guard isRunning, !directCheckInFlight else { return }

        // Already showing a playing song from the adapter: nothing to find.
        if let current = currentState, current.isPlaying, !isCompetingMedia { return }

        // Only ask apps that are already open — asking a closed one would
        // launch it.
        let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)

        let candidates: [MusicApp] = [.appleMusic, .spotify].filter { running.contains($0.bundleIdentifier) }

        guard !candidates.isEmpty else { return }

        directCheckInFlight = true

        Task { @MainActor [weak self] in

            defer { self?.directCheckInFlight = false }

            for app in candidates {

                guard let found = await Self.readPlayer(app) else { continue }

                self?.adoptDirect(found, app: app)
                return
            }
        }
    }

    private struct DirectReading {
        let title: String
        let artist: String
        let duration: TimeInterval
        let position: TimeInterval
    }

    /// What the app says it's playing right now, or nil if it isn't.
    private static func readPlayer(_ app: MusicApp) async -> DirectReading? {

        let name = app == .appleMusic ? "Music" : "Spotify"

        // Spotify reports a track's length in milliseconds; Music in seconds.
        let length = app == .spotify ? "(duration of current track) / 1000" : "duration of current track"

        let script = """
        tell application "\(name)"
            if player state is playing then
                return (name of current track) & "\u{1F}" & (artist of current track) & "\u{1F}" & (\(length)) & "\u{1F}" & (player position)
            end if
            return ""
        end tell
        """

        guard case .success(let text) = await AppleScriptRunner.run(script), !text.isEmpty else { return nil }

        let parts = text.components(separatedBy: "\u{1F}")

        guard parts.count >= 4 else { return nil }

        func number(_ text: String) -> TimeInterval {
            TimeInterval(text.replacingOccurrences(of: ",", with: ".")) ?? 0
        }

        return DirectReading(
            title: parts[0],
            artist: parts[1],
            duration: number(parts[2]),
            position: number(parts[3])
        )
    }

    /// Music is playing and the adapter never said so: show it.
    private func adoptDirect(_ reading: DirectReading, app: MusicApp) {

        // The adapter may have caught up while we were asking.
        if let current = currentState, current.isPlaying, !isCompetingMedia { return }

        debugLog("🛟 Direct detection: \(reading.title) (\(app.rawValue)) is playing.")

        isCompetingMedia = false
        restoreToken = nil

        // Keep the artwork if it's the same song we already knew.
        let artwork = lastSupportedState.flatMap { $0.title == reading.title ? $0.artwork : nil }

        let state = MusicPlaybackState(
            app: app,
            title: reading.title,
            artist: reading.artist,
            artwork: artwork,
            isPlaying: true,
            elapsed: clampElapsed(reading.position, duration: reading.duration),
            duration: reading.duration
        )

        lastSupportedState = state
        currentState = state
        baseElapsed = state.elapsed
        baseTimestamp = .now
        playbackRate = 1

        stateSubject.send(state)
    }

    // MARK: - Start Adapter

    private func startAdapter() {

        guard
            FileManager.default.fileExists(
                atPath:
                    adapterScriptPath
            )
        else {

            debugLog(
                "❌ Adapter script not found:"
            )

            debugLog(
                adapterScriptPath
            )

            return
        }

        guard
            FileManager.default.fileExists(
                atPath:
                    frameworkPath
            )
        else {

            debugLog(
                "❌ Adapter framework not found:"
            )

            debugLog(
                frameworkPath
            )

            return
        }

        let newProcess =
            Process()

        newProcess.executableURL =
            URL(
                fileURLWithPath:
                    "/usr/bin/perl"
            )

        newProcess.arguments = [

            adapterScriptPath,

            frameworkPath,

            "stream",

            "--no-diff"
        ]

        let pipe =
            Pipe()

        newProcess.standardOutput =
            pipe

        newProcess.standardError =
            FileHandle.nullDevice

        process =
            newProcess

        outputPipe =
            pipe

        do {

            try newProcess.run()

            debugLog(
                "✅ MediaRemote Adapter started"
            )

        } catch {

            debugLog(
                "❌ Failed to start MediaRemote Adapter:"
            )

            debugLog(
                error
            )

            process =
                nil

            outputPipe =
                nil

            return
        }

        readAdapterOutput(
            from:
                pipe
        )
    }

    // MARK: - Read Adapter Output

    private func readAdapterOutput(
        from pipe:
            Pipe
    ) {

        DispatchQueue(
            label:
                "com.island.mediaremote.reader",

            qos:
                .userInitiated
        )
        .async { [weak self] in

            guard
                let self
            else {
                return
            }

            let handle =
                pipe.fileHandleForReading

            var buffer =
                Data()

            while
                self.isRunning
            {

                let chunk =
                    handle.availableData

                guard
                    !chunk.isEmpty
                else {
                    break
                }

                buffer.append(
                    chunk
                )

                while
                    let newlineRange =
                        buffer.range(
                            of:
                                Data([0x0A])
                        )
                {

                    let lineData =
                        buffer.subdata(
                            in:
                                0..<newlineRange.lowerBound
                        )

                    buffer.removeSubrange(
                        0...newlineRange.lowerBound
                    )

                    guard
                        let line =
                            String(
                                data:
                                    lineData,

                                encoding:
                                    .utf8
                            )
                    else {
                        continue
                    }

                    let cleanLine =
                        line.trimmingCharacters(
                            in:
                                .whitespacesAndNewlines
                        )

                    guard
                        !cleanLine.isEmpty
                    else {
                        continue
                    }

                    DispatchQueue.main.async {
                        [weak self] in

                        self?.handleAdapterLine(
                            cleanLine
                        )
                    }
                }
            }
        }
    }

    // MARK: - Handle Adapter Line

    private func handleAdapterLine(
        _ line:
            String
    ) {

        debugLog(
            "📦 ADAPTER:",
            line
        )

        guard
            let data =
                line.data(
                    using:
                        .utf8
                )
        else {
            return
        }

        do {

            let message =
                try JSONDecoder()
                    .decode(
                        AdapterMessage.self,
                        from:
                            data
                    )

            guard
                message.type ==
                    "data"
            else {
                return
            }

            guard
                let payload =
                    message.payload
            else {
                return
            }

            handlePayload(
                payload
            )

        } catch {

            debugLog(
                "❌ Adapter JSON decode failed:"
            )

            debugLog(
                error
            )

            debugLog(
                "RAW:"
            )

            debugLog(
                line
            )
        }
    }

    // MARK: - Handle Payload

    private func handlePayload(
        _ payload:
            AdapterPayload
    ) {

        let bundleIdentifier =
            payload.bundleIdentifier

        debugLog(
            "🎯 BUNDLE ID:",
            bundleIdentifier ?? "NIL"
        )

        if let bundleIdentifier {

            currentNowPlayingBundleIdentifier =
                bundleIdentifier
        }

        // -------------------------------------------------------------
        // Unsupported source
        // -------------------------------------------------------------

        guard
            let bundleIdentifier,

            let app =
                MusicApp(
                    bundleIdentifier:
                        bundleIdentifier
                )
        else {

            debugLog(
                "ℹ️ Unsupported Now Playing source:"
                + " \(bundleIdentifier ?? "unknown")"
            )

            handleUnsupportedMedia(
                payload
            )

            return
        }

        // -------------------------------------------------------------
        // Supported music source is back.
        //
        // This immediately ends the competing-media state and updates
        // the saved music state.
        // -------------------------------------------------------------

        isCompetingMedia =
            false

        handleSupportedMusic(
            payload,
            app:
                app
        )
    }

    // MARK: - Unsupported Media

    private func handleUnsupportedMedia(
        _ payload:
            AdapterPayload
    ) {

        let duration =
            max(
                payload.duration ?? 0,
                0
            )

        let rate =
            payload.playbackRate ?? 0

        let isPlaying =
            payload.playing
            ?? (rate > 0.01)

        let isLongFormMedia =
            duration >=
                unsupportedMediaMinimumDuration

        // -------------------------------------------------------------
        // REAL COMPETING MEDIA
        //
        // Example:
        // Safari / WebKit
        // YouTube
        // duration = 580 sec
        // playing = true
        //
        // Hide the island, BUT preserve the music state internally.
        // -------------------------------------------------------------

        if
            isPlaying,
            isLongFormMedia
        {

            guard
                !isCompetingMedia
            else {
                return
            }

            isCompetingMedia =
                true

            debugLog(
                "🎬 Competing media detected."
            )

            debugLog(
                "   Source:"
                + " \(payload.bundleIdentifier ?? "unknown")"
            )

            debugLog(
                "   Title:"
                + " \(payload.title ?? "")"
            )

            debugLog(
                "   Duration:"
                + " \(duration)s"
            )

            debugLog(
                "🚫 Hiding music island."
            )

            // IMPORTANT:
            //
            // DO NOT erase lastSupportedState.
            //
            // The island can disappear while we still remember:
            //
            // Spotify → paused
            // or
            // Apple Music → playing
            //
            // This is what fixes the first-play problem.

            currentState =
                nil

            baseElapsed =
                0

            baseTimestamp =
                .now

            playbackRate =
                0

            stateSubject.send(
                nil
            )

            return
        }

        // -------------------------------------------------------------
        // COMPETING MEDIA STOPPED
        //
        // Restore the last known supported music state.
        //
        // This means the first click on Play/Pause after YouTube stops
        // already knows whether it should control Spotify or Music.
        // -------------------------------------------------------------

        if
            isCompetingMedia,
            !isPlaying
        {

            guard
                let savedState =
                    lastSupportedState
            else {

                isCompetingMedia =
                    false

                return
            }

            debugLog(
                "↩️ Competing media stopped."
            )

            debugLog(
                "🎵 Restoring:"
                + " \(savedState.app.rawValue)"
            )

            isCompetingMedia =
                false

            // The saved state is only what the music app was doing
            // BEFORE the interruption. While something else owned Now
            // Playing, the music app's own events never reached us — so
            // if it was paused (or quit, or skipped tracks) in the
            // meantime, restoring the saved state blindly makes the
            // island resume a song that isn't playing. Ask the app.
            restoreVerified(
                savedState
            )

            return
        }

        // -------------------------------------------------------------
        // SHORT SOUND / NOTIFICATION
        //
        // Do absolutely nothing.
        //
        // WhatsApp notification, notification chime, etc.
        // will therefore not kill the island.
        // -------------------------------------------------------------

        debugLog(
            "🔔 Short/unimportant unsupported event."
        )

        debugLog(
            "   Keeping current music state."
        )
    }

    // MARK: - Verified Restore

    /// Bumped by every real music event, so a slow verification can't
    /// overwrite fresher information.
    private var restoreToken:
        UUID?

    private func restoreVerified(
        _ saved:
            MusicPlaybackState
    ) {

        let bundle =
            saved.app.bundleIdentifier

        // App was quit while something else was playing: nothing to
        // restore. (Also avoids AppleScript launching it just to ask.)
        guard
            !NSRunningApplication
                .runningApplications(withBundleIdentifier: bundle)
                .isEmpty
        else {

            lastSupportedState =
                nil

            return
        }

        let token =
            UUID()

        restoreToken =
            token

        let appName:
            String

        switch saved.app {

        case .appleMusic:
            appName = "Music"

        case .spotify:
            appName = "Spotify"
        }

        let script = """
        tell application "\(appName)"
            return (player state as text) & "|" & (player position as text)
        end tell
        """

        DispatchQueue.global(qos: .userInitiated).async {
            [weak self] in

            let process =
                Process()

            process.executableURL =
                URL(fileURLWithPath: "/usr/bin/osascript")

            process.arguments =
                ["-e", script]

            let outPipe =
                Pipe()

            process.standardOutput =
                outPipe

            process.standardError =
                FileHandle.nullDevice

            var playing =
                false

            var position:
                TimeInterval?

            do {

                try process.run()

                process.waitUntilExit()

                let text =
                    String(
                        data:
                            outPipe.fileHandleForReading
                                .readDataToEndOfFile(),

                        encoding:
                            .utf8
                    )?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    ?? ""

                let parts =
                    text.split(separator: "|", maxSplits: 1)

                if process.terminationStatus == 0,
                   let first = parts.first {

                    playing =
                        first.lowercased() == "playing"

                    if parts.count > 1 {

                        position =
                            TimeInterval(
                                parts[1].replacingOccurrences(
                                    of: ",",
                                    with: "."
                                )
                            )
                    }
                }

            } catch {

                // Couldn't ask (no Automation permission, etc.). Fail
                // SAFE: show paused rather than a phantom "playing".
                playing =
                    false
            }

            DispatchQueue.main.async {
                [weak self] in

                guard
                    let self,
                    self.restoreToken == token,
                    !self.isCompetingMedia
                else {
                    return
                }

                self.restoreToken =
                    nil

                var state =
                    saved

                state.isPlaying =
                    playing

                if let position {

                    state.elapsed =
                        self.clampElapsed(
                            position,
                            duration:
                                state.duration
                        )
                }

                self.lastSupportedState =
                    state

                self.currentState =
                    state

                self.baseElapsed =
                    state.elapsed

                self.baseTimestamp =
                    .now

                self.playbackRate =
                    playing
                        ? 1
                        : 0

                self.stateSubject.send(
                    state
                )

                debugLog(
                    "✅ Restored \(state.app.rawValue) as"
                    + " \(playing ? "playing" : "paused")"
                )
            }
        }
    }

    // MARK: - Supported Music

    /// When we last sent play/pause ourselves (a pause after this is real).
    private var lastUserToggleAt = Date.distantPast

    /// A pause event the stream sent that we're double-checking with the
    /// app itself before showing it.
    private var pendingPauseCheck: UUID?

    private func handleSupportedMusic(
        _ payload: AdapterPayload,
        app: MusicApp,
        verified: Bool = false
    ) {

        // A real event from the music app is fresher than any pending
        // restore verification.
        restoreToken =
            nil

        // -------------------------------------------------------------
        // STALE EVENT GUARD
        //
        // MediaRemote's private stream can occasionally deliver an
        // event late — e.g. the "still playing" notification arriving
        // just after we've already processed a newer "paused" one
        // from a direct pause in Apple Music. Applying it anyway would
        // silently snap the display back to the wrong state until the
        // next real change corrects it.
        //
        // If we can parse this payload's own timestamp and it's
        // OLDER than the last event we actually applied, skip it.
        // Unparseable timestamps fail open (checked as before) rather
        // than risk blocking a legitimate update.
        // -------------------------------------------------------------

        let eventDate =
            parseAdapterTimestamp(
                payload.timestamp
            )

        if
            let eventDate,
            let lastAppliedEventDate,
            eventDate < lastAppliedEventDate
        {

            debugLog(
                "⏮️ Ignoring stale/out-of-order music event"
                + " (\(eventDate) before \(lastAppliedEventDate))."
            )

            return
        }

        if let eventDate {

            lastAppliedEventDate =
                eventDate
        }

        let duration =
            max(
                payload.duration ?? 0,
                0
            )

        let rate =
            payload.playbackRate
            ?? 0

        let isPlaying:
            Bool

        if let playing =
            payload.playing {

            isPlaying =
                playing

        } else {

            isPlaying =
                rate > 0.01
        }

        // -------------------------------------------------------------
        // FALSE-PAUSE GUARD
        //
        // Apple Music's stream sometimes reports "rate 0" for a moment
        // while it's really still playing (between songs on a station,
        // buffering, or while another process starts web audio). Showing
        // that as Paused is the glitch. When something that WAS playing
        // is suddenly reported paused, and we didn't cause it, ask the app
        // itself first and only believe the pause if it agrees.
        // -------------------------------------------------------------
        if
            !verified,
            !isPlaying,
            let previous = lastSupportedState,
            previous.isPlaying,
            previous.title == (payload.title ?? ""),
            Date().timeIntervalSince(lastUserToggleAt) > 2
        {
            let check = UUID()
            pendingPauseCheck = check

            let appName = app == .appleMusic ? "Music" : "Spotify"

            Task { @MainActor [weak self] in

                let outcome = await AppleScriptRunner.run(
                    "tell application \"\(appName)\" to return player state as text"
                )

                guard let self, self.pendingPauseCheck == check else { return }

                self.pendingPauseCheck = nil

                if case .success(let text) = outcome, text.lowercased() == "playing" {
                    debugLog("⏭️ Ignoring a false pause — \(appName) is still playing.")
                    return
                }

                self.handleSupportedMusic(payload, app: app, verified: true)
            }

            return
        }

        // A real update supersedes any pause check still waiting.
        pendingPauseCheck = nil

        var reportedElapsed =
            max(
                payload.elapsedTimeNow
                    ?? payload.elapsedTime
                    ?? 0,

                0
            )

        // The moment of pausing: the stream can still carry the position
        // from the PREVIOUS pause for an instant, which made the bar jump
        // back and forth. Playing → paused on the same track never moves
        // backwards, so keep where we were.
        if
            !isPlaying,
            let previous = currentState,
            previous.isPlaying,
            previous.title == (payload.title ?? ""),
            reportedElapsed < previous.elapsed
        {
            reportedElapsed = previous.elapsed
        }

        baseElapsed =
            reportedElapsed

        baseTimestamp =
            .now

        playbackRate =
            rate

        let safeElapsed =
            clampElapsed(
                reportedElapsed,

                duration:
                    duration
            )

        // MARK: Artwork

        var artwork:
            NSImage?

        if
            let artworkBase64 =
                payload.artworkData,

            let artworkData =
                Data(
                    base64Encoded:
                        artworkBase64
                )
        {

            artwork =
                NSImage(
                    data:
                        artworkData
                )
        }

        // MARK: Create state

        let state =
            MusicPlaybackState(

                app:
                    app,

                title:
                    payload.title
                    ?? "",

                artist:
                    payload.artist
                    ?? "",

                artwork:
                    artwork,

                isPlaying:
                    isPlaying,

                elapsed:
                    safeElapsed,

                duration:
                    duration
            )

        // -------------------------------------------------------------
        // SAVE IT.
        //
        // This survives unsupported media taking over Now Playing.
        // -------------------------------------------------------------

        lastSupportedState =
            state

        currentState =
            state

        stateSubject.send(
            state
        )

        debugLog(
            "🎵 \(state.title)"
            + " | \(app.rawValue)"
            + " | playing: \(isPlaying)"
            + " | elapsed: \(safeElapsed)"
            + " | duration: \(duration)"
        )
    }

    // MARK: - Local Progress

    private func advanceProgress() {

        guard
            isRunning,

            var state =
                currentState,

            state.isPlaying
        else {
            return
        }

        let delta =
            Date()
                .timeIntervalSince(
                    baseTimestamp
                )

        let newElapsed =
            baseElapsed
            + (
                max(
                    delta,
                    0
                )
                *
                max(
                    playbackRate,
                    0
                )
            )

        let finalElapsed =
            clampElapsed(
                newElapsed,

                duration:
                    state.duration
            )

        state.elapsed =
            finalElapsed

        currentState =
            state

        // Keep the saved state synchronized too.
        lastSupportedState =
            state

        stateSubject.send(
            state
        )

        if
            state.duration > 0,

            finalElapsed >=
                state.duration
        {

            state.isPlaying =
                false

            currentState =
                state

            lastSupportedState =
                state

            stateSubject.send(
                state
            )
        }
    }

    // MARK: - Clamp

    private func clampElapsed(
        _ value:
            TimeInterval,

        duration:
            TimeInterval
    ) -> TimeInterval {

        let safe =
            max(
                value,
                0
            )

        guard
            duration > 0
        else {
            return safe
        }

        return min(
            safe,
            duration
        )
    }

    // MARK: - Playback Commands

    func togglePlayPause() {

        lastUserToggleAt = Date()


        sendCommand(
            2
        )
    }

    func skipForward() {

        sendCommand(
            4
        )
    }

    func skipBackward() {

        sendCommand(
            5
        )
    }

    func seek(
        to position:
            TimeInterval
    ) {

        guard
            let state =
                currentState
                ?? lastSupportedState
        else {

            debugLog(
                "🚫 No supported music state available for seek."
            )

            return
        }

        let clampedPosition =
            clampElapsed(
                position,

                duration:
                    state.duration
            )

        debugLog(
            "⏩ Seeking \(state.app.rawValue) to "
            + "\(clampedPosition)s"
        )

        sendDirectMusicSeek(
            clampedPosition,

            app:
                state.app
        )
    }
    // MARK: - Command Routing

    private func sendCommand(
        _ command:
            Int
    ) {

        // -------------------------------------------------------------
        // THIS IS THE IMPORTANT FIX.
        //
        // If competing media temporarily cleared currentState,
        // fall back to the last supported music state.
        // -------------------------------------------------------------

        guard
            let state =
                currentState
                ?? lastSupportedState
        else {

            debugLog(
                "🚫 No supported music state available."
            )

            return
        }

        let targetApp =
            state.app

        let targetBundle =
            targetApp.bundleIdentifier

        if
            currentNowPlayingBundleIdentifier
                == targetBundle
        {

            debugLog(
                "🎯 Sending MediaRemote command to:"
                + " \(targetBundle)"
            )

            sendMediaRemoteCommand(
                command
            )

            return
        }

        // -------------------------------------------------------------
        // Another app is currently Now Playing.
        //
        // Send directly to the remembered music app.
        // -------------------------------------------------------------

        debugLog(
            "🔀 Current Now Playing:"
            + " \(currentNowPlayingBundleIdentifier ?? "unknown")"
            + " | Target music app:"
            + " \(targetBundle)"
        )

        sendDirectMusicAppCommand(
            command,
            app:
                targetApp
        )
    }

    // MARK: - MediaRemote Command

    private func sendMediaRemoteCommand(
        _ command:
            Int
    ) {

        let commandProcess =
            Process()

        commandProcess.executableURL =
            URL(
                fileURLWithPath:
                    "/usr/bin/perl"
            )

        commandProcess.arguments = [

            adapterScriptPath,

            frameworkPath,

            "send",

            "\(command)"
        ]

        commandProcess.standardOutput =
            FileHandle.nullDevice

        commandProcess.standardError =
            FileHandle.nullDevice

        do {

            try commandProcess.run()

        } catch {

            debugLog(
                "❌ Failed to send MediaRemote command:"
            )

            debugLog(
                error
            )
        }
    }

    // MARK: - Direct Music App Command

    private func sendDirectMusicAppCommand(
        _ command:
            Int,

        app:
            MusicApp
    ) {

        let script =
            appleScriptFor(
                command:
                    command,

                app:
                    app
            )

        guard
            !script.isEmpty
        else {

            debugLog(
                "🚫 No direct command available."
            )

            return
        }

        runAppleScript(
            script,
            label: "command \(command)",
            app: app
        )
    }

    // MARK: - AppleScript

    private func appleScriptFor(
        command:
            Int,

        app:
            MusicApp
    ) -> String {

        switch app {

        case .appleMusic:

            switch command {

            case 2:

                return """
                tell application "Music"
                    playpause
                end tell
                """

            case 4:

                return """
                tell application "Music"
                    next track
                end tell
                """

            case 5:

                return """
                tell application "Music"
                    previous track
                end tell
                """

            default:

                return ""
            }

        case .spotify:

            switch command {

            case 2:

                return """
                tell application "Spotify"
                    playpause
                end tell
                """

            case 4:

                return """
                tell application "Spotify"
                    next track
                end tell
                """

            case 5:

                return """
                tell application "Spotify"
                    previous track
                end tell
                """

            default:

                return ""
            }
        }
    }

    // MARK: - Models

    private struct AdapterMessage:
        Decodable {

        let type:
            String

        let diff:
            Bool?

        let payload:
            AdapterPayload?
    }

    private struct AdapterPayload:
        Decodable {

        let bundleIdentifier:
            String?

        let parentApplicationBundleIdentifier:
            String?

        let playing:
            Bool?

        let title:
            String?

        let artist:
            String?

        let album:
            String?

        let composer:
            String?

        let duration:
            TimeInterval?

        let elapsedTime:
            TimeInterval?

        let elapsedTimeNow:
            TimeInterval?

        let timestamp:
            String?

        let artworkMimeType:
            String?

        let artworkData:
            String?

        let playbackRate:
            Double?
    }
    // MARK: - Direct Music App Seek

    private func sendDirectMusicSeek(
        _ position:
            TimeInterval,

        app:
            MusicApp
    ) {

        let applicationName:
            String

        switch app {

        case .appleMusic:

            applicationName =
                "Music"

        case .spotify:

            applicationName =
                "Spotify"
        }

        let script = """
        tell application "\(applicationName)"
            set player position to \(position)
        end tell
        """

        runAppleScript(
            script,
            label: "seek",
            app: app
        )
    }

    // MARK: - AppleScript runner

    /// Runs an AppleScript WITHOUT touching the main thread.
    ///
    /// This used to be `NSAppleScript.executeAndReturnError` on the main
    /// queue. That call is synchronous: the whole UI — every button,
    /// every hover, every animation — freezes until the target app
    /// answers, which can take hundreds of milliseconds (or seconds if
    /// the app is busy or a permission prompt is up). That's the path
    /// taken whenever ANOTHER app is the current Now Playing (a browser
    /// tab, say) and a music button is pressed, which is exactly when
    /// "the buttons just stopped working" for a moment.
    ///
    /// `osascript` as a child process keeps the Automation permission
    /// attributed to this app and runs entirely off the main thread.
    private func runAppleScript(
        _ script: String,
        label: String,
        app: MusicApp
    ) {

        DispatchQueue.global(qos: .userInitiated).async {

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = FileHandle.nullDevice

            let errorPipe = Pipe()
            process.standardError = errorPipe

            do {

                try process.run()

            } catch {

                debugLog("❌ Could not run osascript: \(error)")
                return
            }

            process.waitUntilExit()

            let errorText = String(
                data: errorPipe.fileHandleForReading.readDataToEndOfFile(),
                encoding: .utf8
            ) ?? ""

            if process.terminationStatus != 0 {

                debugLog("❌ AppleScript \(label) failed: \(errorText)")

                if errorText.contains("-1743") {

                    debugLog(
                        "⚠️ Automation permission required for:"
                        + " \(app.rawValue) — System Settings →"
                        + " Privacy & Security → Automation"
                    )
                }

            } else {

                debugLog("✅ Direct music \(label) sent: \(app.rawValue)")
            }
        }
    }
}
