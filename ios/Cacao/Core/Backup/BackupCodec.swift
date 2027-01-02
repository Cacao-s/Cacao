import CryptoKit
import Foundation
import ZIPFoundation

struct BackupManifest: Codable, Equatable, Sendable {
  var formatVersion = 1
  var schemaVersion: Int
  var appVersion: String
  var platform = "ios"
  var createdAt: String
  var encrypted = false
  var kdf: KdfParams?
}

struct KdfParams: Codable, Equatable, Sendable {
  var salt: String
  var memoryKib: Int
  var iterations: Int
  var parallelism: Int
  var nonce: String
}

enum BackupError: Error, Equatable {
  case notCacao, needsPassword, wrongPassword, tooNew, otherFamily
}

enum BackupCodec {
  static func pack(database: Data, manifest: BackupManifest, password: String?) throws -> Data {
    var manifest = manifest
    var payload = database
    if let password {
      let nonce = AES.GCM.Nonce()
      let kdf = KdfParams(
        salt: Argon2.randomBytes(Argon2.saltLength).unpaddedBase64, memoryKib: Argon2.memoryKib,
        iterations: Argon2.iterations, parallelism: 1, nonce: Data(nonce).unpaddedBase64)
      let box = try AES.GCM.seal(database, using: key(password, kdf), nonce: nonce)
      payload = box.ciphertext + box.tag
      manifest.encrypted = true
      manifest.kdf = kdf
    }
    let archive = try Archive(accessMode: .create)
    try add(JSONEncoder().encode(manifest), as: "manifest.json", to: archive)
    try add(payload, as: password == nil ? "cacao.db" : "cacao.db.enc", to: archive)
    guard let data = archive.data else { throw CocoaError(.fileWriteUnknown) }
    return data
  }

  static func unpack(_ data: Data, password: String?) throws(BackupError) -> Data {
    guard let archive = try? Archive(data: data, accessMode: .read, pathEncoding: nil),
      let json = extract("manifest.json", from: archive),
      let manifest = try? JSONDecoder().decode(LenientManifest.self, from: json)
    else { throw .notCacao }
    guard manifest.schemaVersion <= AppDatabase.schemaVersion else { throw .tooNew }
    guard manifest.encrypted == true else {
      guard let database = extract("cacao.db", from: archive) else { throw .notCacao }
      return database
    }
    guard let password else { throw .needsPassword }
    guard let kdf = manifest.kdf, let nonceData = Data(unpaddedBase64: kdf.nonce),
      let nonce = try? AES.GCM.Nonce(data: nonceData), let key = try? key(password, kdf),
      let payload = extract("cacao.db.enc", from: archive), payload.count > 16,
      let box = try? AES.GCM.SealedBox(
        nonce: nonce, ciphertext: payload.dropLast(16), tag: payload.suffix(16))
    else { throw .notCacao }
    guard let database = try? AES.GCM.open(box, using: key) else { throw .wrongPassword }
    return database
  }

  private struct LenientManifest: Decodable {
    var schemaVersion: Int
    var encrypted: Bool?
    var kdf: KdfParams?
  }

  private static func key(_ password: String, _ kdf: KdfParams) throws -> SymmetricKey {
    guard kdf.parallelism == 1, let salt = Data(unpaddedBase64: kdf.salt),
      let bytes = Argon2.derive(
        password, salt: salt, memoryKib: kdf.memoryKib, iterations: kdf.iterations)
    else { throw BackupError.notCacao }
    return SymmetricKey(data: bytes)
  }

  private static func add(_ data: Data, as name: String, to archive: Archive) throws {
    try archive.addEntry(
      with: name, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate
    ) { position, size in
      Data(data.dropFirst(Int(position)).prefix(size))
    }
  }

  private static func extract(_ name: String, from archive: Archive) -> Data? {
    guard let entry = archive[name] else { return nil }
    var output = Data()
    guard (try? archive.extract(entry) { output.append($0) }) != nil else { return nil }
    return output
  }
}
