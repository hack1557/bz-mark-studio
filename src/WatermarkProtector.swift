import Foundation
import CryptoKit

enum WatermarkProtector {
    static let fileExtension = "wmenc"
    private static let magic = Data("BZWM1".utf8)
    private static let passphrase = "bz-mark-studio-builtin-watermark-v1"

    private static var key: SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data(passphrase.utf8)))
    }

    static func decrypt(_ data: Data) -> Data? {
        guard data.starts(with: magic) else { return nil }
        let sealedData = data.dropFirst(magic.count)
        do {
            let box = try AES.GCM.SealedBox(combined: sealedData)
            return try AES.GCM.open(box, using: key)
        } catch {
            return nil
        }
    }
}
