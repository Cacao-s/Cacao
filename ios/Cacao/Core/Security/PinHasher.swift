import Clibsodium
import Foundation

enum Argon2 {
  static let memoryKib = 19_456
  static let iterations = 2
  static let hashLength = 32
  static let saltLength = 16

  static func derive(
    _ secret: String, salt: Data, memoryKib: Int, iterations: Int, length: Int = hashLength
  ) -> Data? {
    guard sodium_init() >= 0, salt.count == saltLength,
      (8...262_144).contains(memoryKib), (1...16).contains(iterations), (16...64).contains(length)
    else { return nil }
    var output = [UInt8](repeating: 0, count: length)
    let bytes = secret.utf8.map(CChar.init(bitPattern:))
    let status = crypto_pwhash(
      &output, UInt64(length), bytes, UInt64(bytes.count), [UInt8](salt),
      UInt64(iterations), memoryKib * 1024, crypto_pwhash_ALG_ARGON2ID13)
    return status == 0 ? Data(output) : nil
  }

  static func randomBytes(_ count: Int) -> Data {
    var generator = SystemRandomNumberGenerator()
    return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
  }
}

enum PinHasher {
  static func hash(_ secret: String) -> String {
    let salt = Argon2.randomBytes(Argon2.saltLength)
    guard
      let hash = Argon2.derive(
        secret, salt: salt, memoryKib: Argon2.memoryKib, iterations: Argon2.iterations)
    else { fatalError("Argon2id failed: not enough memory") }
    return
      "$argon2id$v=19$m=\(Argon2.memoryKib),t=\(Argon2.iterations),p=1$\(salt.unpaddedBase64)$\(hash.unpaddedBase64)"
  }

  static func verify(_ secret: String, against phc: String) -> Bool {
    let parts = phc.split(separator: "$", omittingEmptySubsequences: false).map(String.init)
    guard parts.count == 6, parts[1] == "argon2id", parts[2] == "v=19",
      let parameters = parts[3].wholeMatch(of: /m=(\d+),t=(\d+),p=1/),
      let memory = Int(parameters.1), let iterations = Int(parameters.2),
      let salt = Data(unpaddedBase64: parts[4]), let expected = Data(unpaddedBase64: parts[5]),
      let actual = Argon2.derive(
        secret, salt: salt, memoryKib: memory, iterations: iterations, length: expected.count)
    else { return false }
    return zip(actual, expected).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
  }
}

extension Data {
  var unpaddedBase64: String {
    base64EncodedString().trimmingCharacters(in: CharacterSet(charactersIn: "="))
  }

  init?(unpaddedBase64 text: String) {
    self.init(base64Encoded: text + String(repeating: "=", count: (4 - text.count % 4) % 4))
  }
}
