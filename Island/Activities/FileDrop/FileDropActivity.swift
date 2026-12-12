import SwiftUI
import Combine

/// Drives the shelf + "bring a file to the notch" activity.
///
/// Redesigned from the original two-tile (shelf vs AirDrop) split:
/// dropping a file anywhere on the panel now always goes to the shelf.
/// AirDrop is a separate action — a button inside the shelf view that
/// hands whatever's currently in the shelf to the real system picker.
///
/// Drag detection is two-stage, per direct request:
///   - `isDragNear` — true the instant a compatible drag enters the
///     generous catch zone. Drives a glow ONLY; does not take
///     ownership of the island (Music, if playing, keeps showing).
///   - `isDragHovering` — true `FileDropConfiguration.dragRevealDelay`
///     seconds after that, IF the drag is still near. This is what
///     actually takes ownership and shows the full panel.
///
/// `isActive` — and therefore ownership — is driven by `isDragHovering`
/// and `shelfItems`, deliberately NOT `isDragNear`: the glow phase is
/// meant to layer on top of whatever's already showing, not preempt it.
@MainActor
final class FileDropActivity: ObservableObject {

    static let kind: ActivityKind = .fileDrop

    @Published private(set) var isActive: Bool = false

    @Published private(set) var shelfItems: [ShelfItem] = []

    /// A conversion is running (the Convert button shows progress).
    @Published private(set) var isConverting = false

    /// Instant, cosmetic-only — see the type doc above.
    @Published private(set) var isDragNear = false

    /// Delayed, ownership-taking — see the type doc above.
    @Published private(set) var isDragHovering = false

    /// Item count shown on the panel while hovering, before the drop —
    /// comes from the drag session's item providers, not
    /// `shelfItems.count`.
    @Published private(set) var draggedItemCount = 0

    /// True for `FileDropConfiguration.postDropRevealDuration` right
    /// after a drop — `FileDropIslandView` uses this to force the
    /// expanded layout briefly before collapsing back to the compact
    /// chip row on its own.
    @Published private(set) var isShowingFreshReveal = false

    private let isActiveSubject =
        CurrentValueSubject<Bool, Never>(false)

    var isActivePublisher: AnyPublisher<Bool, Never> {
        isActiveSubject.eraseToAnyPublisher()
    }

    /// Set by `AppDelegate` — actually presenting the system AirDrop
    /// sheet needs an `NSView`/`NSWindow` to anchor to, which this
    /// activity has no business owning itself.
    var presentAirDropPicker: (([URL]) -> Void)?

    private var expiryTimers: [UUID: Timer] = [:]
    private var revealCollapseWorkItem: DispatchWorkItem?
    private var dragRevealWorkItem: DispatchWorkItem?
    private var dragExitDebounceWorkItem: DispatchWorkItem?

    // MARK: - Drag Lifecycle

    /// Called the instant a compatible drag enters the catch zone.
    /// Safe to call repeatedly (e.g. as the item count changes) —
    /// updates `draggedItemCount` each time, but only arms the
    /// reveal-delay timer once per drag session (`isDragNear` guards
    /// that).
    func dragEntered(itemCount: Int) {

        // Turned off in Settings: dragging to the notch does nothing.
        guard AppSettings.fileDropMode != .off else { return }


        // Cancels a pending debounced exit (see `dragExited` below) —
        // the drag came back before it fired, so nothing should reset.
        dragExitDebounceWorkItem?.cancel()
        dragExitDebounceWorkItem = nil

        draggedItemCount = itemCount

        guard !isDragNear else { return }

        isDragNear = true

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isDragNear else { return }
            self.isDragHovering = true
            self.publishActive()
        }

        dragRevealWorkItem = work

        DispatchQueue.main.asyncAfter(
            deadline: .now() + FileDropConfiguration.dragRevealDelay,
            execute: work
        )
    }

    /// Called when the drag leaves the catch zone without being dropped.
    ///
    /// Debounced, deliberately — even with a generous catch zone, a
    /// brief, imprecise wobble in cursor position (very common on a
    /// trackpad-driven drag) would otherwise immediately cancel the
    /// half-second reveal timer and reset `isDragNear`, restarting the
    /// whole sequence from zero. That's what was actually behind the
    /// reported flickering: the exit was real, correct, and immediate
    /// every single time the cursor so much as twitched near the
    /// boundary. Waiting a short grace period before actually resetting
    /// anything — canceled if the drag re-enters first — fixes that
    /// without needing pixel-perfect steadiness from the user.
    func dragExited() {

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.dragRevealWorkItem?.cancel()
            self.dragRevealWorkItem = nil
            self.isDragNear = false
            self.isDragHovering = false
            self.publishActive()
        }

        dragExitDebounceWorkItem = work

        DispatchQueue.main.asyncAfter(
            deadline: .now() + FileDropConfiguration.dragExitGracePeriod,
            execute: work
        )
    }

    // MARK: - Drop Handling

    /// The only drop destination now — see the type doc above for why
    /// the old shelf/AirDrop tile split went away.
    func dropOnShelf(files: [DroppedFile]) {

        guard AppSettings.fileDropMode != .off || pending != nil else { return }


        dragRevealWorkItem?.cancel()
        dragRevealWorkItem = nil
        dragExitDebounceWorkItem?.cancel()
        dragExitDebounceWorkItem = nil

        guard !files.isEmpty else {
            isDragNear = false
            isDragHovering = false
            publishActive()
            return
        }

        let now = Date()
        let expiresAt = now.addingTimeInterval(FileDropConfiguration.shelfDuration)

        let newItems = files.map {
            ShelfItem(
                url: $0.url,
                originalURL: $0.originalURL,
                displayName: $0.displayName,
                addedAt: now,
                expiresAt: expiresAt
            )
        }

        shelfItems.append(contentsOf: newItems)

        for item in newItems {
            scheduleExpiry(for: item)
        }

        isDragNear = false
        isDragHovering = false
        triggerFreshReveal()
        publishActive()
    }

    /// Triggered by the AirDrop button inside the shelf view — hands
    /// everything CURRENTLY in the shelf to the real system picker.
    /// There's nothing for this activity to keep showing afterward (see
    /// the AirDrop-receiving conversation: we can mirror at most, never
    /// own, that flow), so this is fire-and-forget from here on.
    func airDropShelfItems() {

        guard !shelfItems.isEmpty else { return }

        presentAirDropPicker?(shelfItems.map(\.url))
    }

    /// Converts what's on the shelf to `target`. The results land on the
    /// shelf as new files; the originals stay where they are.
    // MARK: - Drop zones (Convert, Compress, AirDrop, Shelf)

    /// The four windows a dragged file can be dropped on.
    enum Zone: String, CaseIterable, Identifiable {
        case shelf, convert, airDrop, compress
        var id: String { rawValue }

        static let defaultOrder: [Zone] = [.convert, .airDrop, .shelf, .compress]
    }

    /// Files dropped on Convert or Compress, waiting for a choice of format
    /// or method.
    struct PendingDrop: Identifiable {
        let id = UUID()
        let zone: Zone
        let files: [DroppedFile]
    }

    @Published private(set) var pending: PendingDrop?

    /// "Converting…" while it works; the outcome after.
    @Published private(set) var workMessage: String?
    @Published private(set) var isWorkingOnDrop = false
    @Published private(set) var resultURLs: [URL] = []

    private var pendingTimeout: DispatchWorkItem?
    private var resultClear: DispatchWorkItem?

    /// A file was dropped on one of the zones.
    func drop(files: [DroppedFile], on zone: Zone) {

        guard !files.isEmpty else { return }

        switch zone {

        case .shelf:
            dropOnShelf(files: files)

        case .airDrop:
            endDrag()
            presentAirDropPicker?(files.map(\.url))

        case .convert, .compress:
            endDrag()
            resultURLs = []
            workMessage = nil
            pending = PendingDrop(zone: zone, files: files)
            publishActive()
            schedulePendingTimeout()
        }
    }

    private func endDrag() {

        dragRevealWorkItem?.cancel()
        dragRevealWorkItem = nil
        dragExitDebounceWorkItem?.cancel()
        dragExitDebounceWorkItem = nil

        isDragNear = false
        isDragHovering = false
    }

    /// Nothing to convert to: offer the other window for the same files.
    func switchPending(to zone: Zone) {

        guard let pending, !isWorkingOnDrop else { return }

        self.pending = PendingDrop(zone: zone, files: pending.files)
        schedulePendingTimeout()
    }

    func cancelPending() {

        pendingTimeout?.cancel()
        pending = nil
        isWorkingOnDrop = false
        publishActive()
    }

    private func schedulePendingTimeout() {

        pendingTimeout?.cancel()

        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isWorkingOnDrop else { return }
            self.cancelPending()
        }

        pendingTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (pendingHasNothingToOffer ? 8 : 30), execute: work)
    }

    private var pendingHasNothingToOffer: Bool {
        pending?.zone == .convert && pendingTargets.isEmpty
    }

    /// Formats the dropped files can become.
    var pendingTargets: [ConversionTarget] {
        FileConverter.targets(for: pending?.files.map(\.url) ?? [])
    }

    var pendingCompressions: [CompressionOption] {
        FileCompressor.options(for: pending?.files.map(\.url) ?? [])
    }

    private func jobs(for files: [DroppedFile]) -> [(source: URL, name: String, home: URL)] {
        files.map {
            (source: $0.url, name: $0.displayName, home: OutputLocation.folder(forOriginal: $0.originalURL))
        }
    }

    private func jobs(for items: [ShelfItem]) -> [(source: URL, name: String, home: URL)] {
        items.map {
            (source: $0.url, name: $0.displayName, home: OutputLocation.folder(forOriginal: $0.originalURL))
        }
    }

    /// Converts what was dropped on the Convert zone.
    func convertPending(to target: ConversionTarget) {

        guard let pending, !isWorkingOnDrop else { return }

        run(jobs(for: pending.files), working: "Converting…") { jobs in
            await FileConverter.convert(jobs, to: target)
        } done: { count in
            "Converted \(count) file\(count == 1 ? "" : "s") to \(target.title)"
        }
    }

    /// Compresses what was dropped on the Compress zone.
    func compressPending(using option: CompressionOption) {

        guard let pending, !isWorkingOnDrop else { return }

        run(jobs(for: pending.files), working: "Compressing…") { jobs in
            await FileCompressor.compress(jobs, using: option)
        } done: { count in
            option == .zip ? "Zipped to \(count) archive" : "Made \(count) smaller file\(count == 1 ? "" : "s")"
        }
    }

    /// Right-click on a shelf file: convert it where it came from.
    func convertShelfItem(_ item: ShelfItem, to target: ConversionTarget) {

        run(jobs(for: [item]), working: "Converting…") { jobs in
            await FileConverter.convert(jobs, to: target)
        } done: { _ in
            "Converted to \(target.title)"
        }
    }

    func compressShelfItem(_ item: ShelfItem, using option: CompressionOption) {

        run(jobs(for: [item]), working: "Compressing…") { jobs in
            await FileCompressor.compress(jobs, using: option)
        } done: { _ in
            option == .zip ? "Zipped" : "Made a smaller file"
        }
    }

    func airDropShelfItem(_ item: ShelfItem) {
        presentAirDropPicker?([item.url])
    }

    func convertShelf(to target: ConversionTarget) {

        guard !shelfItems.isEmpty else { return }

        run(jobs(for: shelfItems), working: "Converting…") { jobs in
            await FileConverter.convert(jobs, to: target)
        } done: { count in
            "Converted \(count) file\(count == 1 ? "" : "s") to \(target.title)"
        }
    }

    private func run(
        _ jobs: [(source: URL, name: String, home: URL)],
        working: String,
        operation: @escaping ([(source: URL, name: String, home: URL)]) async -> [URL],
        done: @escaping (Int) -> String
    ) {

        guard !isWorkingOnDrop else { return }

        isWorkingOnDrop = true
        isConverting = true
        workMessage = working
        resultURLs = []
        publishActive()

        Task { [weak self] in

            let results = await operation(jobs)

            guard let self else { return }

            self.isWorkingOnDrop = false
            self.isConverting = false
            self.resultURLs = results
            self.workMessage = results.isEmpty ? "Couldn't do that with this file" : done(results.count)

            if !results.isEmpty { Haptics.confirm() }

            // The choice is made; leave the outcome up a moment.
            self.pendingTimeout?.cancel()
            self.pending = nil

            self.publishActive()

            let clear = DispatchWorkItem { [weak self] in
                self?.workMessage = nil
                self?.resultURLs = []
                self?.publishActive()
            }

            self.resultClear?.cancel()
            self.resultClear = clear

            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: clear)
        }
    }

    func revealResults() {
        NSWorkspace.shared.activateFileViewerSelecting(resultURLs)
    }

    func removeShelfItem(_ id: UUID) {

        guard let item = shelfItems.first(where: { $0.id == id }) else {
            return
        }

        shelfItems.removeAll { $0.id == id }

        expiryTimers[id]?.invalidate()
        expiryTimers[id] = nil

        ShelfFileStore.remove(item.url)

        publishActive()
    }

    /// Called once a shelf item has been delivered somewhere new via
    /// drag-out (see `ShelfItemDragSource`). The copy has landed at its
    /// destination, so this just cleans up the now-redundant shelf copy.
    /// The original file was never touched, so there's nothing to undo.
    func completeExport(_ id: UUID) {
        removeShelfItem(id)
    }

    /// The red trash button — "discard the shelf." Clears everything at
    /// once, distinct from `removeShelfItem`'s one-at-a-time delete.
    func clearShelf() {

        for item in shelfItems {
            expiryTimers[item.id]?.invalidate()
            ShelfFileStore.remove(item.url)
        }

        expiryTimers.removeAll()
        shelfItems.removeAll()

        publishActive()
    }

    /// Called by `AppDelegate` when the user clicks anywhere outside
    /// the expanded island — see `WindowManager.onOutsideClickWhileFileDropExpanded`.
    /// Cancels an in-progress reveal early rather than waiting out its
    /// remaining duration. A held-button drag can't really be
    /// interrupted by a "click" (there's no button-up), so this is
    /// mainly about `isShowingFreshReveal`; the drag flags are reset
    /// too regardless, defensively.
    func dismissExpandedState() {

        // A click elsewhere closes the choose-a-format panel too (unless it's
        // mid-job, which finishes on its own).
        if !isWorkingOnDrop {
            pendingTimeout?.cancel()
            pending = nil
            workMessage = nil
            resultURLs = []
        }


        dragRevealWorkItem?.cancel()
        dragRevealWorkItem = nil
        dragExitDebounceWorkItem?.cancel()
        dragExitDebounceWorkItem = nil

        isDragNear = false
        isDragHovering = false

        revealCollapseWorkItem?.cancel()
        revealCollapseWorkItem = nil
        isShowingFreshReveal = false

        publishActive()
    }

    // MARK: - Expiry

    private func scheduleExpiry(for item: ShelfItem) {

        let timer = Timer.scheduledTimer(
            withTimeInterval: FileDropConfiguration.shelfDuration,
            repeats: false
        ) { [weak self] _ in

            Task { @MainActor [weak self] in
                self?.removeShelfItem(item.id)
            }
        }

        expiryTimers[item.id] = timer
    }

    private func triggerFreshReveal() {

        isShowingFreshReveal = true

        revealCollapseWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            self?.isShowingFreshReveal = false
        }

        revealCollapseWorkItem = work

        DispatchQueue.main.asyncAfter(
            deadline: .now() + FileDropConfiguration.postDropRevealDuration,
            execute: work
        )
    }

    private func publishActive() {

        let shouldBeActive = isDragHovering || !shelfItems.isEmpty || pending != nil || workMessage != nil

        guard shouldBeActive != isActive else { return }

        isActive = shouldBeActive
        isActiveSubject.send(shouldBeActive)
    }

    // MARK: - Activity Lifecycle

    func didBecomeActive() {}

    /// Shouldn't really happen — `fileDrop` sits above every other
    /// content activity except calls — but handled cleanly regardless:
    /// a hovering (not-yet-dropped) drag gets cancelled rather than
    /// left in a stuck state. Items already in the shelf are untouched
    /// and keep expiring on their own schedule in the background.
    func didResignActive() {

        dragRevealWorkItem?.cancel()
        dragRevealWorkItem = nil
        dragExitDebounceWorkItem?.cancel()
        dragExitDebounceWorkItem = nil
        isDragNear = false
        isDragHovering = false
    }

    // MARK: - Sizing

    var compactSize: CGSize {
        CGSize(
            width: DesignTokens.FileDropMetrics.compactWidth,
            height: DesignTokens.FileDropMetrics.compactHeight
        )
    }

    /// Two sizes now, not one — per direct request: the Shelf/AirDrop
    /// button row shouldn't be visible at all until something's
    /// actually been dropped, at which point the island grows smoothly
    /// into the taller size to reveal it.
    /// The drop panel (four zones) and the panel for choosing a format.
    

    /// The panel's height for what it's showing: the four windows, a choice
    /// of formats (as tall as its rows), or an outcome.
    private var zonesHeight: CGFloat {

        let notch = DesignTokens.FileDropMetrics.notchKeepClearHeight

        // header row (34) + gap (10), then the options in rows of 46.
        func choice(count: Int, perRow: Int) -> CGFloat {
            let rows = max(1, min(3, Int((Double(count) / Double(perRow)).rounded(.up))))
            return 34 + 10 + CGFloat(rows) * 46 + CGFloat(rows - 1) * 8
        }

        let body: CGFloat

        if let pending {
            if isWorkingOnDrop {
                body = 34 + 10 + 40
            } else if pending.zone == .convert {
                body = pendingTargets.isEmpty ? 34 + 10 + 88 : choice(count: pendingTargets.count, perRow: 4)
            } else {
                body = choice(count: pendingCompressions.count, perRow: 2)
            }
        } else if workMessage != nil {
            body = 112
        } else {
            body = 84
        }

        return notch + 8 + body + 18
    }

    var showsZones: Bool {
        (isDragHovering && AppSettings.fileDropMode == .zones) || pending != nil || workMessage != nil
    }

    var expandedSize: CGSize {
        if showsZones { return CGSize(width: 372, height: zonesHeight) }

        return shelfItems.isEmpty
            ? CGSize(
                width: DesignTokens.FileDropMetrics.expandedEmptyWidth,
                height: DesignTokens.FileDropMetrics.expandedEmptyHeight
            )
            : CGSize(
                width: DesignTokens.FileDropMetrics.expandedWithItemsWidth,
                height: DesignTokens.FileDropMetrics.expandedWithItemsHeight
            )
    }

    // MARK: - Rendering

    @ViewBuilder
    func islandView(isExpanded: Bool) -> some View {

        FileDropIslandView(
            activity: self,
            isExpanded: isExpanded
        )
    }
}

extension FileDropActivity: Activity {}
