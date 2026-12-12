import AppKit
import SwiftUI

/// "Report a Problem": an email to support with what's needed to fix it —
/// the version, the Mac, which features are on, and (only if you tick it)
/// the latest ARC crash log. You see all of it before it's sent.
@MainActor
enum BugReport {

    /// Facts about this install. Nothing personal: no names, files, songs,
    /// events or licence key.
    static func diagnostics() -> String {

        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersionString

        var model = [CChar](repeating: 0, count: 64)
        var size = model.count
        sysctlbyname("hw.model", &model, &size, nil, 0)

        let notch = DesignTokens.NotchMetrics.measured.map { "\(Int($0.width)) x \(Int($0.height)) pt" } ?? "none"

        let lines = [
            "ARC \(version) (\(build))",
            "macOS \(os)",
            "Mac: \(String(cString: model))",
            "Notch: \(notch)",
            "Displays: \(NSScreen.screens.count)",
            "Launcher style: \((UserDefaults.standard.string(forKey: AppSettings.Key.launcherStyle) ?? "classic"))",
            "Liquid Glass: \(AppSettings.liquidGlassEnabled ? "on" : "off")",
            "Shortcuts: \(AppSettings.globalShortcutsEnabled ? "on" : "off")",
            "File drop: \(AppSettings.fileDropMode.rawValue)"
        ]

        return lines.joined(separator: "\n")
    }

    /// The newest ARC crash log from the last two weeks, if any.
    static func latestCrashLog() -> URL? {

        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DiagnosticReports")

        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []

        let cutoff = Date().addingTimeInterval(-14 * 86400)

        return files
            .filter { ($0.lastPathComponent.hasPrefix("ARC") || $0.lastPathComponent.hasPrefix("Island")) && $0.pathExtension == "ips" }
            .compactMap { url -> (URL, Date)? in
                guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      date > cutoff else { return nil }
                return (url, date)
            }
            .max { $0.1 < $1.1 }?
            .0
    }

    static func send(note: String, includeCrashLog: Bool) {

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let subject = "ARC \(version) problem report"
        let body = "\(note)\n\n— — —\n\(diagnostics())\n"

        var items: [Any] = [body]
        var crash: URL?

        if includeCrashLog, let log = latestCrashLog() {
            items.append(log)
            crash = log
        }

        // Mail's compose window, with the crash log attached.
        if let service = NSSharingService(named: .composeEmail), service.canPerform(withItems: items) {
            service.recipients = [LicenseConfig.supportEmail]
            service.subject = subject
            service.perform(withItems: items)
            return
        }

        // No Mail set up: a plain mailto, and the crash log shown to attach.
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = LicenseConfig.supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]

        if let url = components.url { NSWorkspace.shared.open(url) }
        if let crash { NSWorkspace.shared.activateFileViewerSelecting([crash]) }
    }
}

/// The sheet you see before anything is sent.
struct BugReportSheet: View {

    @Environment(\.dismiss) private var dismiss

    @State private var note = ""
    @State private var includeCrashLog = true

    private var crashLog: URL? { BugReport.latestCrashLog() }

    var body: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Report a Problem").font(.title2.bold())

            Text("What happened? What did you expect?")
                .foregroundStyle(.secondary)

            TextEditor(text: $note)
                .font(.body)
                .frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.15)))

            DisclosureGroup("What will be sent") {
                Text(BugReport.diagnostics())
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }

            if let crashLog {
                Toggle("Attach the latest crash log (\(crashLog.lastPathComponent))", isOn: $includeCrashLog)
            }

            Text("Nothing is sent until you press Send in your email. No names, files, songs, events or licence keys are included.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Continue in Mail…") {
                    BugReport.send(note: note, includeCrashLog: includeCrashLog && crashLog != nil)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}
