import AppKit
import CommonCrypto
import CryptoKit

/// Password protection applies to manual backups only. Folder peers keep using archive v1.
enum BackupProtection {
    private static let format = "Ekagra-AES256GCM-PBKDF2SHA256-v1"
    private struct Envelope: Codable {
        let protection: String
        let salt: Data
        let sealed: Data
    }

    enum Failure: LocalizedError {
        case passwordRequired, cannotOpen, cannotEncrypt
        var errorDescription: String? {
            switch self {
            case .passwordRequired: return "This backup requires a password."
            case .cannotOpen: return "Check your password and make sure the backup file is intact."
            case .cannotEncrypt: return "Couldn’t protect the backup. No backup was written."
            }
        }
    }

    private static func key(_ password: String, salt: Data) throws -> SymmetricKey {
        var bytes = [UInt8](repeating: 0, count: 32)
        defer { bytes.withUnsafeMutableBytes { _ = memset_s($0.baseAddress, $0.count, 0, $0.count) } }
        let status = password.withCString { chars in
            salt.withUnsafeBytes { raw in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), chars, password.utf8.count,
                                      raw.bindMemory(to: UInt8.self).baseAddress, raw.count,
                                      CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &bytes, 32)
            }
        }
        guard status == kCCSuccess else { throw Failure.cannotEncrypt }
        return SymmetricKey(data: bytes)
    }

    static func protect(_ data: Data, password: String) throws -> Data {
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, 16, &salt) == errSecSuccess else { throw Failure.cannotEncrypt }
        let key = try key(password, salt: Data(salt))
        guard let sealed = try AES.GCM.seal(data, using: key, authenticating: Data(format.utf8)).combined else {
            throw Failure.cannotEncrypt
        }
        return try JSONEncoder().encode(Envelope(protection: format, salt: Data(salt), sealed: sealed))
    }

    static func open(_ data: Data, password: String?) throws -> Data {
        guard let box = try? JSONDecoder().decode(Envelope.self, from: data) else { return data }
        guard box.protection == format, box.salt.count == 16 else { throw Failure.cannotOpen }
        guard let password else { throw Failure.passwordRequired }
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: box.sealed),
                                    using: key(password, salt: box.salt), authenticating: Data(format.utf8))
        } catch { throw Failure.cannotOpen }
    }

    @MainActor static func prompt(creating: Bool) -> String? {
        let alert = NSAlert()
        alert.messageText = creating ? "Protect this backup" : "Unlock this backup"
        alert.informativeText = creating
            ? "Use at least 12 characters. Keep your password somewhere safe. Ekagra can’t recover it."
            : "Enter the password used when exporting this backup."
        let password = NSSecureTextField(frame: NSRect(x: 0, y: creating ? 32 : 0, width: 300, height: 24))
        password.placeholderString = "Password"
        let confirm = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        confirm.placeholderString = "Repeat password"
        let fields = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: creating ? 56 : 24))
        fields.addSubview(password)
        if creating { fields.addSubview(confirm) }
        alert.accessoryView = fields
        alert.addButton(withTitle: creating ? "Protect Backup" : "Unlock")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = password
        while alert.runModal() == .alertFirstButtonReturn {
            if !creating || (password.stringValue.count >= 12 && password.stringValue == confirm.stringValue) {
                return password.stringValue
            }
            alert.informativeText = "Enter matching passwords with at least 12 characters."
        }
        return nil
    }
}
