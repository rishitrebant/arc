import SwiftUI
import QuickLookThumbnailing
import AppKit
import UniformTypeIdentifiers

/// Renders `FileDropActivity`'s states:
///   - compact: a file preview on the left (matching where Music shows
///     album art) and a static shelf icon on the right (matching where
///     Music shows the waveform)
///   - expanded: one unified panel that's simultaneously the drop
///     target AND the shelf grid — see `FileDropActivity`'s type doc
///     for why the old two-tile shelf/AirDrop split was replaced with
///     this plus a dedicated AirDrop button
///
/// Same fixed-canvas architecture as `MusicIslandView`: this view's own
/// outer frame always reports the SAME size regardless of internal
/// state (matching Music's own 390×200, since that's still the largest
/// activity and what `WindowManager`'s window is actually sized around)
/// — visible content sizes/positions itself within that fixed frame
/// instead. This is what keeps activity-to-activity ownership changes
/// from re-triggering the parent-recentering flakiness that same trick
/// was built to eliminate for Music's own compact↔expanded morph.
struct FileDropIslandView: View {

    @ObservedObject var activity: FileDropActivity
    let isExpanded: Bool

    @State private var isTargetedForDrop = false

    /// Per direct request: use the exact same morph as Music's own
    /// compact↔expanded transition, rather than a custom-tuned variant
    /// — a previous attempt at a "gentler" spring for FileDrop's larger
    /// size swing is reverted here in favor of literally matching
    /// `AnimationTokens.shapeMorph`, used directly below.

    /// `isExpanded` alone only reflects hover — IslandRootView has no
    /// idea a drop just happened, or that a drag has committed to
    /// showing the panel. Both cases are folded in here, used
    /// everywhere below instead of the raw `isExpanded` parameter.
    /// (Deliberately NOT `isDragNear` — that's the glow-only phase,
    /// which layers on top of whatever's already showing rather than
    /// taking over the island; see `FileDropActivity`'s type doc.)
    private var effectiveExpanded: Bool {
        isExpanded || activity.isShowingFreshReveal || activity.isDragHovering || activity.showsZones
    }

    // Shared canvas size every activity's outer view reports, regardless
    // of its own content size — see the type doc above. Now that
    // FileDrop's "has items" state (367×225) is taller than Music's own
    // 390×200, this reads the genuinely shared constant rather than
    // Music's own metrics directly, so both stay consistent with
    // whichever is currently largest.
    private var canvasSize: CGSize {
        DesignTokens.sharedCanvasSize
    }

    private var visibleSize: CGSize {
        guard effectiveExpanded else {
            return CGSize(
                width: DesignTokens.FileDropMetrics.compactWidth,
                height: DesignTokens.FileDropMetrics.compactHeight
            )
        }
        // Two expanded sizes, not one — see `FileDropActivity.expandedSize`'s
        // doc comment. Reading it directly here (rather than duplicating
        // the same empty/has-items branch) keeps this single source of
        // truth for which size applies right now.
        return activity.expandedSize
    }

    private var horizontalInset: CGFloat {
        (canvasSize.width - visibleSize.width) / 2
    }

    /// Drives the morph: false for the first frame, so the panel grows out of
    /// the notch instead of appearing at full size.
    @State private var morphExpanded = false

    var body: some View {

        IslandMorphSurface(
            isExpanded: morphExpanded,
            compactSize: activity.compactSize,
            expandedSize: activity.expandedSize
        ) {
            compactRow
        } expanded: {
            expandedPanel
        }
        // "Make the colour change to wherever the file is taken, so it looks
        // like it's accepting."
        .overlay(alignment: .top) {
            if isTargetedForDrop {
                IslandShape(
                    topRadius: DesignTokens.Shape.expandedTopRadius,
                    bottomRadius: DesignTokens.Shape.expandedBottomRadius
                )
                .fill(Color.accentColor.opacity(0.18))
                .frame(width: activity.expandedSize.width, height: activity.expandedSize.height)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        // Size changes inside the open panel (zones, choices, the shelf)
        // glide too.
        .animation(AnimationTokens.shapeMorph(isExpanding: true), value: activity.expandedSize)
        .animation(.easeOut(duration: 0.15), value: isTargetedForDrop)
        .onChange(of: effectiveExpanded, initial: true) { _, wanted in
            // One beat after appearing, so the first frame is the compact
            // pill and the open is a real morph.
            DispatchQueue.main.async {
                withAnimation(AnimationTokens.shapeMorph(isExpanding: wanted)) {
                    morphExpanded = wanted
                }
            }
        }
        .onDrop(
            of: [.fileURL],
            isTargeted: Binding(
                get: { isTargetedForDrop },
                set: { targeted in
                    isTargetedForDrop = targeted
                    if targeted {
                        // Keeps the drag state alive while the cursor is
                        // anywhere within the (much taller, once expanded)
                        // panel — see `DragCatchLayer`.
                        activity.dragEntered(itemCount: activity.draggedItemCount)
                    }
                }
            )
        ) { providers in
            resolveDroppedFiles(from: providers) { files in
                guard !files.isEmpty else { return }
                activity.dropOnShelf(files: files)
            }
            return true
        }
    }

    // MARK: - Compact
    //
    // X positions use Music's OWN constants (`compactEdgePadding`,
    // `compactIconSize`) — per direct request, this keeps left/right
    // placement identical to Music's compact layout by construction. Y
    // uses THIS activity's own `compactContentCenterY` (true geometric
    // center) instead — see that constant's doc comment for why
    // reusing Music's own Y value doesn't apply here.

    private var compactRow: some View {

        ZStack {

            // LEFT — most recently added file's preview, where Music
            // shows album art. Local coordinates only, no extra
            // centering offset — `compactRow` already renders inside a
            // frame that's exactly `visibleSize` (263 wide) and is
            // already centered within the shared 390-wide canvas by the
            // `.offset(x: horizontalInset)` wrapper around it in `body`.
            // Adding a SECOND centering offset here (the removed
            // `compactHorizontalInset` term) double-counted that shift —
            // which is exactly what put this icon under the notch
            // instead of to its left.
            if let item = activity.shelfItems.last {

                compactPreviewStack(front: item)
                    .position(
                        x: DesignTokens.MusicMetrics.compactEdgePadding
                            + DesignTokens.MusicMetrics.compactIconSize / 2,
                        y: DesignTokens.FileDropMetrics.compactContentCenterY
                    )
            }

            // RIGHT — static shelf logo, where Music shows the waveform.
            // Same fix — local coordinates only.
            Group {
                if activity.shelfItems.count > 1 {
                    Text("\(activity.shelfItems.count)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(DesignTokens.Color.primaryText)
                        .contentTransition(.numericText())
                } else {
                    Image(systemName: "tray.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.Color.secondaryText)
                }
            }
            .animation(.easeOut(duration: 0.15), value: activity.shelfItems.count)
                .position(
                    x: DesignTokens.FileDropMetrics.compactWidth
                        - DesignTokens.MusicMetrics.compactEdgePadding
                        - DesignTokens.MusicMetrics.compactIconSize / 2,
                    y: DesignTokens.FileDropMetrics.compactContentCenterY
                )
        }
    }

    /// Apple-style stack: the newest file's preview in front, up to two
    /// older ones peeking out behind it, slightly rotated and dimmed.
    /// Only the front card is draggable.
    private func compactPreviewStack(front item: ShelfItem) -> some View {

        let size = DesignTokens.MusicMetrics.compactIconSize
        let items = activity.shelfItems
        let behind = Array(items.dropLast().suffix(2).reversed())

        return ZStack {

            ForEach(Array(behind.enumerated()), id: \.element.id) { index, older in

                ShelfThumbnail(url: older.url, size: size)
                    .rotationEffect(.degrees(index == 0 ? -9 : 8))
                    .offset(x: index == 0 ? -2.5 : 2.5, y: index == 0 ? -1.5 : -2.5)
                    .opacity(index == 0 ? 0.75 : 0.5)
            }

            ShelfThumbnail(url: item.url, size: size)
                .overlay(
                    ShelfItemDragSource(item: item) { id in
                        activity.completeExport(id)
                    }
                )
        }
        .frame(width: size, height: size)
    }

    // MARK: - Expanded (unified drop-zone + shelf grid)

    private var shelfPanel: some View {

        VStack(spacing: 0) {

            // Reserves the physical notch cutout — per direct
            // measurement, nothing renders in this region at all.
            Color.clear
                .frame(height: DesignTokens.FileDropMetrics.notchKeepClearHeight)

            // Top-right trash — "discard the shelf" — only shown once
            // there's something TO discard.
            if !activity.shelfItems.isEmpty {
                HStack {
                    Spacer()
                    Button {
                        activity.clearShelf()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(DesignTokens.Color.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, DesignTokens.FileDropMetrics.shelfGridPadding)
                .padding(.top, 6)
                .padding(.bottom, 6)
            }

            // The inset "well" — per direct request, gives the
            // content area its own distinct rounded surface instead of
            // sitting flush against the panel's own black background.
            // Wraps BOTH the empty-state placeholder and the populated
            // grid, so the panel always has this same chrome regardless
            // of content.
            wellContent
                .padding(.horizontal, DesignTokens.FileDropMetrics.shelfGridPadding)
                .padding(.top, activity.shelfItems.isEmpty ? 6 : 0)
                .padding(.bottom, activity.shelfItems.isEmpty ? 16 : 0)

            if !activity.shelfItems.isEmpty {

                // Per direct request, not visible at all until this
                // point; this whole branch only exists once there's at
                // least one item, and the smooth grow into the taller
                // canvas size that makes room for it is handled by the
                // `.animation` keyed to `shelfItems.isEmpty` up in
                // `body`.
                bottomActionRow
            }
        }
    }

    private var wellContent: some View {

        Group {
            if activity.shelfItems.isEmpty {

                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 26, weight: .medium))
                    Text("Drop files to add them to the shelf")
                        .font(.system(size: 12))
                }
                .foregroundStyle(DesignTokens.Color.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            } else {

                shelfGrid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(
                cornerRadius: DesignTokens.FileDropMetrics.shelfWellCornerRadius,
                style: .continuous
            )
            .fill(DesignTokens.Color.shelfWellBackground)
        )
    }

    private var bottomActionRow: some View {

        let targets = FileConverter.targets(for: activity.shelfItems.map(\.url))

        return HStack(spacing: DesignTokens.FileDropMetrics.bottomButtonSpacing) {

            // Convert: a menu of the formats that fit what's on the shelf.
            Menu {

                ForEach(targets) { target in
                    Button {
                        activity.convertShelf(to: target)
                    } label: {
                        Label("To \(target.title)", systemImage: target.symbol)
                    }
                }

            } label: {

                HStack(spacing: 6) {

                    if activity.isConverting {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12, weight: .semibold))
                    }

                    Text(activity.isConverting ? "Converting…" : "Convert")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(targets.isEmpty ? DesignTokens.Color.secondaryText : DesignTokens.Color.primaryText)
                .frame(maxWidth: .infinity)
                .frame(height: DesignTokens.FileDropMetrics.bottomButtonHeight)
                .glassButtonSurface(Capsule())
                .contentShape(Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .disabled(targets.isEmpty || activity.isConverting)
            .help(targets.isEmpty ? "Nothing on the shelf can be converted" : "Convert the files on the shelf")

            // Hands the whole shelf to the system AirDrop sheet.
            Button {
                activity.airDropShelfItems()
            } label: {
                Text("AirDrop")
                    .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 0.55, green: 0.78, blue: 1.0))
                .frame(maxWidth: .infinity)
                .frame(height: DesignTokens.FileDropMetrics.bottomButtonHeight)
                .background(Capsule().fill(Color(red: 0.11, green: 0.15, blue: 0.24)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignTokens.FileDropMetrics.shelfGridPadding)
        .padding(.bottom, 16)
        .padding(.top, 10)
    }

    private var shelfGrid: some View {

        let columns = [
            GridItem(
                .adaptive(minimum: DesignTokens.FileDropMetrics.shelfItemSize),
                spacing: DesignTokens.FileDropMetrics.shelfGridSpacing
            )
        ]

        return ScrollView {
            LazyVGrid(columns: columns, spacing: DesignTokens.FileDropMetrics.shelfGridSpacing) {
                ForEach(activity.shelfItems) { item in
                    shelfItemView(item)
                }
            }
            .padding(DesignTokens.FileDropMetrics.shelfGridPadding)
        }
        // Only actually scrolls once the grid genuinely overflows the
        // available space — no bounce/rubber-band feel for a handful
        // of items that already fit, which is what made this feel
        // "unnecessarily scrollable."
        .scrollBounceBehavior(.basedOnSize)
    }

    private func shelfItemView(_ item: ShelfItem) -> some View {

        ShelfItemTile(
            activity: activity,
            item: item,
            onRemove: { activity.removeShelfItem(item.id) },
            onExport: { activity.completeExport($0) }
        )
    }

    // MARK: - Shared

    private func fileIcon(for url: URL) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .scaledToFit()
    }
}

// MARK: - Drop zones

extension FileDropIslandView {

    /// The panel: four drop windows while a file is being dragged in, the
    /// choice of format or method after a drop on Convert or Compress, the
    /// outcome after that — otherwise the shelf itself.
    fileprivate var expandedPanel: some View {

        Group {
            if activity.showsZones {
                zonesContent
            } else {
                shelfPanel
            }
        }
    }

    fileprivate var zonesContent: some View {

        VStack(spacing: 0) {

            Color.clear.frame(height: DesignTokens.FileDropMetrics.notchKeepClearHeight)

            Group {
                if let pending = activity.pending {
                    chooser(for: pending)
                } else if let message = activity.workMessage {
                    resultPanel(message)
                } else {
                    zonesGrid
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .frame(maxHeight: .infinity)
        }
    }

    private var zonesGrid: some View {

        let order = LauncherLayout.shared.dropOrder

        return HStack(spacing: 8) {
            ForEach(order) { zone in
                DropZoneTile(zone: zone, activity: activity)
            }
        }
    }

    // MARK: Choosing

    private func chooser(for pending: FileDropActivity.PendingDrop) -> some View {

        let isConvert = pending.zone == .convert
        let urls = pending.files.map(\.url)

        return VStack(alignment: .leading, spacing: 10) {

            HStack(spacing: 10) {

                ShelfThumbnail(url: urls[0], size: 34)

                VStack(alignment: .leading, spacing: 1) {

                    Text(pending.files.count == 1 ? pending.files[0].displayName : "\(pending.files.count) files")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignTokens.Color.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(
                        pending.files.count == 1
                            ? FileConverter.kindDescription(of: urls[0])
                            : "Choose how to \(isConvert ? "convert" : "compress") them"
                    )
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.secondaryText)
                }

                Spacer(minLength: 0)

                Button {
                    activity.cancelPending()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DesignTokens.Color.secondaryText)
                        .frame(width: 26, height: 26)
                        .glassButtonSurface(Circle())
                }
                .buttonStyle(.plain)
            }

            if activity.isWorkingOnDrop {

                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(activity.workMessage ?? "Working…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DesignTokens.Color.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            } else if isConvert {

                let targets = activity.pendingTargets

                if targets.isEmpty {
                    VStack(spacing: 10) {
                        emptyChoice("ARC can't convert this kind of file.")
                        Button {
                            activity.switchPending(to: .compress)
                        } label: {
                            Text("Compress it instead")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(DesignTokens.Color.primaryText)
                                .padding(.horizontal, 14)
                                .frame(height: 30)
                                .glassButtonSurface(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                            ForEach(targets) { target in
                                choiceButton(target.title, symbol: target.symbol) {
                                    activity.convertPending(to: target)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollDisabled(targets.count <= 12)
                }

            } else {

                let options = activity.pendingCompressions

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                        ForEach(options) { option in
                            choiceButton(option.title, symbol: option.symbol) {
                                activity.compressPending(using: option)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func choiceButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {

        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(DesignTokens.Color.primaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .glassButtonSurface(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func emptyChoice(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(DesignTokens.Color.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Outcome

    private func resultPanel(_ message: String) -> some View {

        VStack(spacing: 10) {

            Spacer(minLength: 0)

            Image(systemName: activity.resultURLs.isEmpty ? "exclamationmark.circle" : "checkmark.circle.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(activity.resultURLs.isEmpty ? DesignTokens.Color.secondaryText : DesignTokens.Color.chargingAccent)

            Text(message)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.primaryText)
                .multilineTextAlignment(.center)

            if !activity.resultURLs.isEmpty {
                Button {
                    activity.revealResults()
                } label: {
                    Text("Show in Finder")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(DesignTokens.Color.primaryText)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .glassButtonSurface(Capsule())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One of the four windows: a tile a file can be dropped onto. It lights
/// up while a drag is over it.
private struct DropZoneTile: View {

    let zone: FileDropActivity.Zone
    @ObservedObject var activity: FileDropActivity

    @State private var isTargeted = false

    private var title: String {
        switch zone {
        case .convert: return "Convert"
        case .airDrop: return "AirDrop"
        case .shelf: return "Shelf"
        case .compress: return "Compress"
        }
    }

    private var subtitle: String {
        switch zone {
        case .convert: return "Change format"
        case .airDrop: return "Send nearby"
        case .shelf: return "Keep it here"
        case .compress: return "Zip or shrink"
        }
    }

    private var symbol: String {
        switch zone {
        case .convert: return "arrow.triangle.2.circlepath"
        case .airDrop: return "airplayaudio"
        case .shelf: return "tray.and.arrow.down.fill"
        case .compress: return "arrow.down.right.and.arrow.up.left"
        }
    }

    private var tint: Color {
        switch zone {
        case .convert: return Color(red: 1.0, green: 0.62, blue: 0.04)
        case .airDrop: return DesignTokens.Color.airDropAccent
        case .shelf: return Color(red: 0.55, green: 0.40, blue: 0.90)
        case .compress: return Color(red: 0.19, green: 0.82, blue: 0.35)
        }
    }

    var body: some View {

        VStack(spacing: 7) {

            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom))
                )

            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.primaryText)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 84)
        .glassButtonSurface(
            RoundedRectangle(cornerRadius: 18, style: .continuous),
            tint: isTargeted ? tint.opacity(0.55) : nil
        )
        .scaleEffect(isTargeted ? 1.05 : 1)
        .animation(.spring(duration: 0.28, bounce: 0.25), value: isTargeted)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            resolveDroppedFiles(from: providers) { files in
                guard !files.isEmpty else { return }
                activity.drop(files: files, on: zone)
            }
            return true
        }
    }
}

// MARK: - Shelf item tile

/// One file in the expanded shelf: a real content preview, the name
/// underneath, and a remove button that only appears on hover (Apple's
/// pattern) instead of sitting on every tile all the time.
///
/// Drag-out goes through `ShelfItemDragSource` (a real AppKit drag
/// source) — see that type for why SwiftUI's `.onDrag` can't be used.
private struct ShelfItemTile: View {

    @ObservedObject var activity: FileDropActivity
    let item: ShelfItem
    let onRemove: () -> Void
    let onExport: (UUID) -> Void

    @State private var isHovering = false

    private var size: CGFloat {
        DesignTokens.FileDropMetrics.shelfItemSize
    }

    var body: some View {

        VStack(spacing: 6) {

            ZStack(alignment: .topTrailing) {

                ShelfThumbnail(url: item.url, size: size)
                    .overlay(
                        ShelfItemDragSource(item: item, onCompleted: onExport)
                    )
                    .scaleEffect(isHovering ? 1.04 : 1)

                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.white, .black.opacity(0.65))
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
                .offset(x: 6, y: -6)
            }
            .frame(width: size, height: size)

            Text(item.displayName)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(DesignTokens.Color.primaryText.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: size)
        }
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .contextMenu {

            let targets = FileConverter.targets(for: [item.url])
            let compressions = FileCompressor.options(for: [item.url])

            if !targets.isEmpty {
                Menu("Convert to") {
                    ForEach(targets) { target in
                        Button {
                            activity.convertShelfItem(item, to: target)
                        } label: {
                            Label(target.title, systemImage: target.symbol)
                        }
                    }
                }
            }

            Menu("Compress") {
                ForEach(compressions) { option in
                    Button {
                        activity.compressShelfItem(item, using: option)
                    } label: {
                        Label(option.title, systemImage: option.symbol)
                    }
                }
            }

            Button {
                activity.airDropShelfItem(item)
            } label: {
                Label("AirDrop…", systemImage: "airplayaudio")
            }

            Divider()

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Label("Show in Finder", systemImage: "folder")
            }

            Button(role: .destructive, action: onRemove) {
                Label("Remove from Shelf", systemImage: "trash")
            }
        }
    }
}

// MARK: - Thumbnail

/// A real Quick Look preview of the file (the actual picture, PDF first
/// page, document preview…), the same source Finder and the Dock use.
/// Shows the file's system icon instantly and crossfades to the preview
/// once it's generated. Content previews get Apple-style rounded
/// corners, a hairline edge and a soft shadow; plain file icons are
/// shown as-is, since they already have their own shape.
struct ShelfThumbnail: View {

    let url: URL
    let size: CGFloat

    @State private var loaded: ShelfThumbnailCache.Entry?

    private var cornerRadius: CGFloat { max(4, size * 0.17) }

    var body: some View {

        ZStack {

            if let loaded, loaded.isContentPreview {

                Image(nsImage: loaded.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.35), radius: size * 0.06, y: size * 0.03)
                    .transition(.opacity)

            } else {

                Image(nsImage: loaded?.image ?? NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .task(id: url) {

            if let cached = ShelfThumbnailCache.shared.cached(for: url, points: size) {
                loaded = cached
                return
            }

            let entry = await ShelfThumbnailCache.shared.load(for: url, points: size)

            withAnimation(.easeOut(duration: 0.18)) {
                loaded = entry
            }
        }
    }
}

/// Generates and caches Quick Look thumbnails so a tile that re-renders
/// (or the compact stack and the grid showing the same file) never
/// regenerates one it already has.
@MainActor
final class ShelfThumbnailCache {

    static let shared = ShelfThumbnailCache()

    final class Entry {
        let image: NSImage
        let isContentPreview: Bool

        init(image: NSImage, isContentPreview: Bool) {
            self.image = image
            self.isContentPreview = isContentPreview
        }
    }

    private let cache = NSCache<NSString, Entry>()

    private func key(_ url: URL, _ points: CGFloat) -> NSString {
        "\(url.path)|\(Int(points))" as NSString
    }

    func cached(for url: URL, points: CGFloat) -> Entry? {
        cache.object(forKey: key(url, points))
    }

    func load(for url: URL, points: CGFloat) async -> Entry? {

        let scale = NSScreen.main?.backingScaleFactor ?? 2

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: points, height: points),
            scale: scale,
            representationTypes: .all
        )

        do {

            let representation =
                try await QLThumbnailGenerator.shared
                    .generateBestRepresentation(for: request)

            let entry = Entry(
                image: representation.nsImage,
                isContentPreview: representation.type != .icon
            )

            cache.setObject(entry, forKey: key(url, points))

            return entry

        } catch {

            return nil
        }
    }
}
