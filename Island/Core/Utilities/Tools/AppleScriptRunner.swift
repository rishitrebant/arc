import Foundation

/// Runs a short AppleScript off the main thread and returns what it printed.
enum AppleScriptRunner {

    enum Outcome {
        case success(String)
        /// macOS hasn't allowed ARC to control that app (error -1743).
        case notAuthorized
        case failure
    }

    static func run(_ script: String) async -> Outcome {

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
                    returning: .success(
                        (String(data: data, encoding: .utf8) ?? "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
            }
        }
    }
}
