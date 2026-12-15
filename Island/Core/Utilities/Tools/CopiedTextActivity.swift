import SwiftUI
import Combine

/// "Copy Text" finished: a brief popup in the notch showing the text that
/// was actually copied, so there's no need to paste it to check.
@MainActor
final class CopiedTextActivity: ObservableObject {

    static let kind: ActivityKind = .copiedText

    @Published private(set) var isActive = false
    @Published private(set) var text = ""

    private let isActiveSubject = CurrentValueSubject<Bool, Never>(false)

    var isActivePublisher: AnyPublisher<Bool, Never> {
        isActiveSubject.eraseToAnyPublisher()
    }

    private var hideWork: DispatchWorkItem?

    /// Longer text stays up a little longer, within reason.
    func show(_ copied: String) {

        let trimmed = copied.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else { return }

        text = trimmed
        isActive = true
        isActiveSubject.send(true)

        hideWork?.cancel()

        let seconds = min(6, max(3, Double(trimmed.count) / 40))
        let work = DispatchWorkItem { [weak self] in self?.hide() }

        hideWork = work

        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func hide() {

        hideWork?.cancel()
        hideWork = nil

        guard isActive else { return }

        isActive = false
        isActiveSubject.send(false)
    }

    // MARK: - Activity

    func didBecomeActive() {}

    func didResignActive() { hide() }

    var shadowAccent: Color? { nil }

    var compactSize: CGSize { expandedSize }

    var expandedSize: CGSize {
        CGSize(width: 340, height: DesignTokens.NotchMetrics.pillHeight + 74)
    }

    @ViewBuilder
    func islandView(isExpanded: Bool) -> some View {
        CopiedTextIslandView(activity: self)
    }
}

extension CopiedTextActivity: Activity {}

private struct CopiedTextIslandView: View {

    @ObservedObject var activity: CopiedTextActivity

    private let accent = Color(red: 0.04, green: 0.52, blue: 1)

    var body: some View {

        let size = activity.expandedSize

        ZStack(alignment: .top) {

            IslandShape(
                topRadius: DesignTokens.Shape.compactTopRadius,
                bottomRadius: 26
            )
            .fill(DesignTokens.Color.islandBackground)
            .frame(width: size.width, height: size.height)

            VStack(alignment: .leading, spacing: 6) {

                Label("Copied", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)

                Text(activity.text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.Color.primaryText)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 22)
            .padding(.top, DesignTokens.NotchMetrics.pillHeight + 2)
            .frame(width: size.width, height: size.height, alignment: .top)
        }
        .frame(width: DesignTokens.sharedCanvasSize.width, height: DesignTokens.sharedCanvasSize.height, alignment: .top)
    }
}
