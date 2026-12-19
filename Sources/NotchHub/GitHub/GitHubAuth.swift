import Foundation
import os
import Security

/// Finds a GitHub token: the GitHub CLI's login first (`gh auth token`), else a personal
/// access token the user pasted, kept in the macOS Keychain. Tokens are never logged.
enum GitHubAuth {
    enum Source: Equatable { case githubCLI, keychain }

    private static let log = Logger(subsystem: "notchhub", category: "github-auth")
    private static let service = "dev.notchhub.github"
    private static let account = "personal-access-token"
    private static let ghPaths = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]

    static func token(skipKeychain: Bool = false) async -> (String, Source)? {
        if !skipKeychain, let pat = readKeychain() { return (pat, .keychain) }
        if let cli = await tokenFromCLI() { return (cli, .githubCLI) }
        return nil
    }

    static var hasCLI: Bool { ghPaths.contains { FileManager.default.isExecutableFile(atPath: $0) } }

    private static func tokenFromCLI() async -> String? {
        guard let gh = ghPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: gh)
                process.arguments = ["auth", "token", "--hostname", "github.com"]
                let out = Pipe()
                process.standardOutput = out
                process.standardError = Pipe()
                do {
                    try process.run()
                } catch {
                    log.error("gh could not start: \(error.localizedDescription, privacy: .public)")
                    continuation.resume(returning: nil)
                    return
                }
                // gh can stall on a locked keychain; don't wait forever.
                let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: killer)
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                killer.cancel()
                let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                guard process.terminationStatus == 0, let token, !token.isEmpty else {
                    log.info("gh has no token (exit \(process.terminationStatus))")
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: token)
            }
        }
    }

    @discardableResult
    static func saveToken(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        deleteToken()
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        if status != errSecSuccess { log.error("Keychain save failed: \(status)") }
        return status == errSecSuccess
    }

    static func deleteToken() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
    }

    private static func readKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
