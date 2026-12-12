import Foundation
import CryptoKit
import IOKit
import Security
import AppKit

/// Everything about selling ARC that you set once. Nothing here is secret:
/// the signing PUBLIC key can only check licences, never make them.
enum LicenseConfig {

    /// Flip to true when you start selling. While false, ARC never locks:
    /// the trial and licence screens exist, but nothing is enforced.
    static let isEnforced = false

    /// Your Cloudflare Worker (see server/README.md).
    static let apiBase = URL(string: "https://arc-license.YOUR-SUBDOMAIN.workers.dev")!

    /// Where "Buy" goes: your checkout page.
    static let buyURL = URL(string: "https://YOUR-STORE.example.com/buy/arc")!

    /// Where bug reports are emailed.
    static let supportEmail = "support@YOUR-DOMAIN.example"

    static let trialDays = 14

    /// How long a stale licence keeps working with no internet.
    static let offlineGraceDays = 14

    /// The public half of the key the Worker signs licences with.
    static let publicKeyBase64 = "/rfypEEkCdtfFmT8s+kIEOe/XLyIpaX/h6LJ852/rx0="
}

/// The trial, and the licence you get when you buy.
///
/// A licence is a small signed token the Worker hands back when a key
/// checks out. ARC verifies the signature on the Mac, so it works offline,
/// and re-asks the Worker about once a week so a cancelled subscription
/// stops working.
@MainActor
final class LicenseManager: ObservableObject {

    static let shared = LicenseManager()

    enum Status: Equatable {
        case trial(daysLeft: Int)
        case trialEnded
        case licensed(plan: String, renews: Date?)
        case lapsed          // had a licence; it ended or couldn't be renewed
    }

    @Published private(set) var status: Status = .trialEnded
    @Published private(set) var isBusy = false
    @Published var message: String?

    private struct Payload: Codable {
        let key: String        // a short fingerprint of the key, never the key
        let machine: String
        let plan: String
        let iat: Double
        let exp: Double        // revalidate by this time
        let renews: Double?    // when the subscription renews or ends
    }

    private var token: String?
    private var payload: Payload?
    private var timer: Timer?

    private init() {

        token = Keychain.read("token")
        payload = token.flatMap(Self.verify)

        if Keychain.read("trialStart") == nil {
            Keychain.write("trialStart", String(Date().timeIntervalSince1970))
        }

        recompute()

        // Quietly keep a subscription current.
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refreshIfNeeded() }
        }
        timer.tolerance = 1800
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        Task { await refreshIfNeeded() }
    }

    /// May ARC run? (Always yes until `LicenseConfig.isEnforced` is on.)
    var isUnlocked: Bool {

        guard LicenseConfig.isEnforced else { return true }

        switch status {
        case .trial, .licensed: return true
        case .trialEnded, .lapsed: return false
        }
    }

    // MARK: - Status

    private func recompute() {

        if let payload {

            let now = Date().timeIntervalSince1970
            let grace = Double(LicenseConfig.offlineGraceDays) * 86400

            if now < payload.exp + grace {
                status = .licensed(
                    plan: payload.plan,
                    renews: payload.renews.map { Date(timeIntervalSince1970: $0) }
                )
                return
            }

            status = .lapsed
            return
        }

        if token != nil {
            status = .lapsed
            return
        }

        let start = Keychain.read("trialStart").flatMap(Double.init).map(Date.init(timeIntervalSince1970:)) ?? Date()
        let end = start.addingTimeInterval(Double(LicenseConfig.trialDays) * 86400)
        let left = Int(ceil(end.timeIntervalSinceNow / 86400))

        status = left > 0 ? .trial(daysLeft: left) : .trialEnded
    }

    // MARK: - Activate

    func activate(key: String) async {

        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            message = "Paste the licence key from your purchase email."
            return
        }

        isBusy = true
        message = nil
        defer { isBusy = false }

        do {

            let reply = try await post("activate", ["key": trimmed, "machine": Self.machineID, "device": Host.current().localizedName ?? "Mac"])

            guard let token = reply["token"] as? String, let payload = Self.verify(token) else {
                message = (reply["error"] as? String) ?? "That key didn't work."
                return
            }

            self.token = token
            self.payload = payload
            Keychain.write("token", token)
            recompute()
            message = "ARC is activated. Thank you!"

        } catch {
            message = "Couldn't reach the licence server. Check your internet connection and try again."
        }
    }

    func deactivate() async {

        guard let token else { return }

        isBusy = true
        defer { isBusy = false }

        // Free the seat; even if the server can't be reached, this Mac is
        // signed out.
        _ = try? await post("deactivate", ["token": token, "machine": Self.machineID])

        self.token = nil
        self.payload = nil
        Keychain.delete("token")
        recompute()
        message = "This Mac is signed out."
    }

    /// About once a week (and at launch), ask whether the subscription is
    /// still going.
    func refreshIfNeeded() async {

        guard let token, let payload else { return }

        let remaining = payload.exp - Date().timeIntervalSince1970

        guard remaining < 3 * 86400 else { return }

        guard let reply = try? await post("validate", ["token": token, "machine": Self.machineID]) else { return }

        if let fresh = reply["token"] as? String, let freshPayload = Self.verify(fresh) {
            self.token = fresh
            self.payload = freshPayload
            Keychain.write("token", fresh)
        } else if (reply["revoked"] as? Bool) == true {
            self.token = nil
            self.payload = nil
            Keychain.delete("token")
        }

        recompute()
    }

    /// For the licence link from a purchase: arc://activate?key=…
    func handle(url: URL) {

        guard url.scheme == "arc", url.host == "activate",
              let key = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "key" })?.value
        else { return }

        Task { await activate(key: key) }
    }

    // MARK: - Network

    private func post(_ path: String, _ body: [String: String]) async throws -> [String: Any] {

        var request = URLRequest(url: LicenseConfig.apiBase.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 20

        let (data, _) = try await URLSession.shared.data(for: request)

        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    /// The signed-in token, for authorising update downloads.
    var downloadToken: String? { token }

    // MARK: - Token

    /// "<payload>.<signature>", both base64url. Valid only if the Worker's
    /// private key signed it and it's for this Mac.
    private static func verify(_ token: String) -> Payload? {

        let parts = token.split(separator: ".", maxSplits: 1).map(String.init)

        guard
            parts.count == 2,
            let payloadData = Data(base64URL: parts[0]),
            let signature = Data(base64URL: parts[1]),
            let keyData = Data(base64Encoded: LicenseConfig.publicKeyBase64),
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
            key.isValidSignature(signature, for: payloadData),
            let payload = try? JSONDecoder().decode(Payload.self, from: payloadData),
            payload.machine == machineID
        else { return nil }

        return payload
    }

    /// A stable, anonymous id for this Mac.
    static var machineID: String {

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }

        let uuid = (IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String) ?? "unknown"

        return SHA256.hash(data: Data(("arc|" + uuid).utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

private extension Data {

    init?(base64URL: String) {

        var text = base64URL.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }

        self.init(base64Encoded: text)
    }
}

/// A few small Keychain helpers: the trial start and the licence live here,
/// so they survive reinstalling ARC.
private enum Keychain {

    private static let service = "com.island.app.license"

    static func read(_ account: String) -> String? {

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]

        var item: CFTypeRef?

        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    static func write(_ account: String, _ value: String) {

        delete(account)

        let item: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: Data(value.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock
        ]

        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ account: String) {

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]

        SecItemDelete(query as CFDictionary)
    }
}
