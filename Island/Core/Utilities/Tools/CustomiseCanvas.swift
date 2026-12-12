import SwiftUI

/// Settings → Customise: the launcher drawn as it really looks. Drag any
/// tile or top-strip item anywhere it fits — drop on the left half of
/// another to go before it, the right half to go after — and the layout
/// moves as you do. Drag to the tray to hide.
struct CustomiseCanvas: View {

    /// The page keeps the tray pinned at the top, so anything can be dragged
    /// out of it (or into it) however far down the layout you've scrolled.
    enum Part { case tray, layout }

    let part: Part

    @ObservedObject private var layout = LauncherLayout.shared

    /// What's being dragged is carried as text: `tile:<name>`, `top:<name>`
    /// or `zone:<name>`.
    private enum Payload {

        case tile(LauncherItem)
        case top(TopBarItem)
        case zone(FileDropActivity.Zone)

        init?(_ text: String) {
            if text.hasPrefix("tile:"), let item = LauncherItem(rawValue: String(text.dropFirst(5))) {
                self = .tile(item)
            } else if text.hasPrefix("top:"), let item = TopBarItem(rawValue: String(text.dropFirst(4))) {
                self = .top(item)
            } else if text.hasPrefix("zone:"), let zone = FileDropActivity.Zone(rawValue: String(text.dropFirst(5))) {
                self = .zone(zone)
            } else {
                return nil
            }
        }
    }

    var body: some View {

        Group {
            switch part {

            case .tray:
                VStack(alignment: .leading, spacing: 8) {
                    caption("Not shown", "Drag here to hide something, or out of here to bring it back.")
                    tray
                }

            case .layout:
                VStack(alignment: .leading, spacing: 22) {

                    caption("Launcher", "What you see when you click the notch.")
                    launcherMock

                    caption("Tools menu", "What's behind the Tools tile.")
                    toolsMock

                    caption("Drop a file on the notch", "Drag the four windows into the order you like.")
                    shelfMock
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: layout.home)
        .animation(.smooth(duration: 0.3), value: layout.tools)
        .animation(.smooth(duration: 0.3), value: layout.topLeft)
        .animation(.smooth(duration: 0.3), value: layout.topRight)
        .animation(.smooth(duration: 0.3), value: layout.dropOrder)
    }

    private func caption(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail).font(.system(size: 12.5)).foregroundStyle(.secondary)
        }
    }

    // MARK: - The launcher

    private var launcherMock: some View {

        island {

            VStack(spacing: 12) {

                // The top strip: one side each of the notch.
                HStack(spacing: 8) {

                    topSlot(.left)

                    Text("notch")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.28))
                        .frame(width: 96, height: 30)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))

                    topSlot(.right)
                }

                // Not movable: what's playing.
                HStack(spacing: 10) {

                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 38, height: 38)
                        .overlay(Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Now Playing").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        Text("Always shown").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
                    }

                    Spacer()
                }

                HStack(spacing: 8) {

                    tileRow(layout.home, place: .home, capacity: LauncherLayout.homeCapacity)

                    mockTile(symbol: "square.grid.2x2.fill", title: "Tools", tint: Color(red: 0.69, green: 0.32, blue: 0.87))
                        .frame(width: 84)
                        .opacity(0.55)
                        .help("The Tools tile is always here")
                }
            }
        }
    }

    private func topSlot(_ side: LauncherLayout.Side) -> some View {

        let items = layout.topItems(in: side)

        return HStack(spacing: 6) {

            ForEach(items) { item in

                HalfDrop(onDrop: { text, after in
                    guard case .top(let moved)? = Payload(text), moved != item else { return false }
                    layout.moveTop(moved, to: side, before: after ? next(after: item, in: items) : item)
                    return true
                }) {
                    topChip(item)
                }
            }

            if items.isEmpty {
                Text("drop here")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.3))
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .dropDestination(for: String.self) { dropped, _ in
            guard case .top(let moved)? = dropped.first.flatMap(Payload.init) else { return false }
            layout.moveTop(moved, to: side)
            return true
        }
    }

    private func topChip(_ item: TopBarItem) -> some View {

        HStack(spacing: 5) {
            Image(systemName: item.symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(item.title)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .glassButtonSurface(Capsule())
        .draggable("top:\(item.rawValue)")
    }

    // MARK: - The Tools menu

    private var toolsMock: some View {

        island {

            VStack(alignment: .leading, spacing: 10) {

                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.16)))
                    Text("Tools").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    Text("\(layout.tools.count)/\(LauncherLayout.toolsCapacity)")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.4))
                }

                tileRow(layout.tools, place: .tools, capacity: LauncherLayout.toolsCapacity)
            }
        }
    }

    // MARK: - Tiles

    private func tileRow(_ items: [LauncherItem], place: LauncherLayout.Place, capacity: Int) -> some View {

        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 84), spacing: 8)],
            alignment: .leading,
            spacing: 8
        ) {

            ForEach(items) { item in

                HalfDrop(onDrop: { text, after in
                    guard case .tile(let moved)? = Payload(text), moved != item else { return false }
                    return layout.move(moved, to: place, before: after ? next(after: item, in: items) : item)
                }) {
                    mockTile(symbol: item.symbol, title: item.gridTitle, tint: item.tint)
                        .draggable("tile:\(item.rawValue)")
                }
            }

            if items.count < capacity {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(height: 54)
                    .overlay(Text("drop here").font(.system(size: 10)).foregroundStyle(.white.opacity(0.3)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { dropped, _ in
            guard case .tile(let moved)? = dropped.first.flatMap(Payload.init) else { return false }
            return layout.move(moved, to: place)
        }
    }

    private func mockTile(symbol: String, title: String, tint: Color) -> some View {

        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .glassButtonSurface(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Dropping a file on the notch

    private var shelfMock: some View {

        island {

            VStack(spacing: 10) {

                HStack(spacing: 8) {

                    ForEach(layout.dropOrder) { zone in

                        HalfDrop(onDrop: { text, after in
                            guard case .zone(let moved)? = Payload(text), moved != zone else { return false }
                            layout.moveZone(moved, before: after ? next(after: zone, in: layout.dropOrder) : zone)
                            return true
                        }) {
                            zoneTile(zone)
                                .draggable("zone:\(zone.rawValue)")
                        }
                    }
                }

                // The shelf itself, empty.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .frame(height: 62)
                    .overlay(
                        VStack(spacing: 4) {
                            Image(systemName: "tray")
                                .font(.system(size: 17, weight: .medium))
                            Text("The shelf — empty. Files you drop here wait for a while.")
                                .font(.system(size: 10.5))
                        }
                        .foregroundStyle(.white.opacity(0.4))
                    )
            }
        }
    }

    private func zoneTile(_ zone: FileDropActivity.Zone) -> some View {

        let (symbol, title, tint): (String, String, Color) = {
            switch zone {
            case .convert: return ("arrow.triangle.2.circlepath", "Convert", Color(red: 1, green: 0.62, blue: 0.04))
            case .airDrop: return ("airplayaudio", "AirDrop", DesignTokens.Color.airDropAccent)
            case .shelf: return ("tray.and.arrow.down.fill", "Shelf", Color(red: 0.55, green: 0.40, blue: 0.90))
            case .compress: return ("arrow.down.right.and.arrow.up.left", "Compress", Color(red: 0.19, green: 0.82, blue: 0.35))
            }
        }()

        return VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 70)
        .glassButtonSurface(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Not shown

    private var tray: some View {

        let hiddenTiles = layout.hidden
        let hiddenTop = layout.topHidden

        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 120), spacing: 8)],
            alignment: .leading,
            spacing: 8
        ) {

            ForEach(hiddenTiles) { item in
                trayChip(symbol: item.symbol, title: item.title, tint: item.tint)
                    .draggable("tile:\(item.rawValue)")
            }

            ForEach(hiddenTop) { item in
                trayChip(symbol: item.symbol, title: item.title, tint: .gray)
                    .draggable("top:\(item.rawValue)")
            }

            if hiddenTiles.isEmpty && hiddenTop.isEmpty {
                Text("Nothing hidden")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
        .dropDestination(for: String.self) { dropped, _ in
            switch dropped.first.flatMap(Payload.init) {
            case .tile(let item)?: return layout.move(item, to: .hidden)
            case .top(let item)?: layout.moveTop(item, to: nil); return true
            default: return false
            }
        }
    }

    private func trayChip(symbol: String, title: String, tint: Color) -> some View {

        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint))
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
    }

    // MARK: - Helpers

    private func next<T: Equatable>(after item: T, in list: [T]) -> T? {
        guard let index = list.firstIndex(of: item), list.indices.contains(index + 1) else { return nil }
        return list[index + 1]
    }

    private func island<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {

        content()
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 28,
                    bottomTrailingRadius: 28,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .fill(Color.black)
            )
            .shadow(color: .black.opacity(0.3), radius: 12, y: 5)
    }
}

/// A drop target that knows which half it was dropped on: left of centre
/// goes before it, right of centre after — so reordering never needs a
/// precise aim.
private struct HalfDrop<Content: View>: View {

    let onDrop: (String, Bool) -> Bool
    @ViewBuilder let content: Content

    @State private var width: CGFloat = 80

    var body: some View {

        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { width = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, new in width = new }
                }
            )
            .dropDestination(for: String.self) { dropped, location in
                guard let text = dropped.first else { return false }
                return onDrop(text, location.x > width / 2)
            }
    }
}

/// The three launcher looks as little previews you click to choose.
struct LauncherStylePicker: View {

    @AppStorage(AppSettings.Key.launcherStyle)
    private var raw = AppSettings.Default.launcherStyle

    var body: some View {

        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(LauncherStyle.allCases) { style in
                card(style)
            }
        }
    }

    private func card(_ style: LauncherStyle) -> some View {

        let selected = raw == style.rawValue

        return Button {
            withAnimation(.smooth(duration: 0.25)) { raw = style.rawValue }
        } label: {

            VStack(spacing: 10) {

                preview(style)
                    .frame(maxWidth: .infinity)
                    .frame(height: 78)
                    .background(
                        UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16, style: .continuous)
                            .fill(Color.black)
                    )

                VStack(spacing: 3) {

                    HStack(spacing: 5) {
                        Text(style.title)
                            .font(.system(size: 13, weight: .semibold))
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color(red: 0.30, green: 0.85, blue: 0.45))
                        }
                    }

                    Text(style.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.08 : 0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        selected ? Color(red: 0.30, green: 0.85, blue: 0.45) : Color.primary.opacity(0.12),
                        lineWidth: selected ? 1.5 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func preview(_ style: LauncherStyle) -> some View {

        let samples: [(String, Color)] = [
            ("clock.fill", DesignTokens.Color.timerAccent),
            ("brain.head.profile", DesignTokens.Color.pomodoroAccent),
            ("doc.on.clipboard.fill", DesignTokens.Color.capsLockAccent),
            ("note.text", NoteActivity.accent)
        ]

        HStack(spacing: 7) {

            ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in

                switch style {

                case .classic:
                    Image(systemName: sample.0)
                        .font(.system(size: 14))
                        .foregroundStyle(sample.1)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.16)))

                case .tiles:
                    Image(systemName: sample.0)
                        .font(.system(size: 13))
                        .foregroundStyle(sample.1)
                        .frame(width: 34, height: 34)
                        .glassButtonSurface(RoundedRectangle(cornerRadius: 11, style: .continuous))

                case .icons:
                    Image(systemName: sample.0)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(LinearGradient(colors: [sample.1.opacity(0.8), sample.1.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                        )

                case .minimal:
                    Image(systemName: sample.0)
                        .font(.system(size: 13))
                        .foregroundStyle(sample.1)
                        .frame(width: 32, height: 32)
                        .glassButtonSurface(Circle())
                }
            }
        }
    }
}
