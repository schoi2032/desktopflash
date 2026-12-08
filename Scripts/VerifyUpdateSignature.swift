import CryptoKit
import Foundation

func verify() throws -> Bool {
    guard CommandLine.arguments.count == 4,
          let key = Data(base64Encoded: CommandLine.arguments[2]),
          let signature = Data(base64Encoded: CommandLine.arguments[3]) else { return false }
    let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), options: .mappedIfSafe)
    let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
    return publicKey.isValidSignature(signature, for: data)
}

guard (try? verify()) == true else {
    FileHandle.standardError.write(Data("The archive signature does not match DesktopFlash’s public key.\n".utf8))
    exit(EXIT_FAILURE)
}
