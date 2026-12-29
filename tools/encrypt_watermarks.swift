import Foundation
import CryptoKit

// 仅用于打包阶段把内置素材转换成不可直接预览的 .wmenc。
// 注意：客户端密钥只能提高直接复制成本，无法阻止逆向二进制获取密钥。
let arguments = CommandLine.arguments
guard arguments.count >= 3, (arguments.count - 1) % 2 == 0 else {
    FileHandle.standardError.write(Data("用法：encrypt_watermarks.swift 输入1 输出1 [输入2 输出2 ...]\n".utf8))
    exit(2)
}

let magic = Data("BZWM1".utf8)
let passphrase = "bz-mark-studio-builtin-watermark-v1"
let key = SymmetricKey(data: SHA256.hash(data: Data(passphrase.utf8)))

var index = 1
while index + 1 < arguments.count {
    let inputURL = URL(fileURLWithPath: arguments[index])
    let outputURL = URL(fileURLWithPath: arguments[index + 1])
    index += 2

    do {
        let plain = try Data(contentsOf: inputURL)
        let sealed = try AES.GCM.seal(plain, using: key)
        guard let combined = sealed.combined else {
            throw NSError(domain: "WatermarkEncryptor", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "无法生成 AES-GCM 数据"])
        }
        var output = magic
        output.append(combined)
        try output.write(to: outputURL, options: .atomic)
        print("已加密：\(inputURL.lastPathComponent) -> \(outputURL.lastPathComponent)")
    } catch {
        FileHandle.standardError.write(Data("加密失败 \(inputURL.path)：\(error)\n".utf8))
        exit(1)
    }
}
