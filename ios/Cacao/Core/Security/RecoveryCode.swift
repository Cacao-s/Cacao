enum RecoveryCode {
  static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")

  static func generate() -> String {
    (0..<4)
      .map { _ in String((0..<4).map { _ in alphabet.randomElement()! }) }
      .joined(separator: "-")
  }

  static func normalize(_ input: String) -> String {
    String(input.uppercased().filter(alphabet.contains))
  }
}
