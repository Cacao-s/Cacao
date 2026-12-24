import Foundation

struct DriveFile: Decodable, Identifiable, Equatable, Sendable {
  let id: String
  let name: String
  var createdTime: String?

  var createdAt: Date? {
    createdTime.flatMap {
      try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
  }
}

func googleURL(_ address: String) -> URL {
  #if DEBUG
    if let fake = UserDefaults.standard.string(forKey: "fakeGoogle") {
      return URL(string: address.replacing("https:/", with: fake, maxReplacements: 1))!
    }
  #endif
  return URL(string: address)!
}

struct DriveClient: Sendable {
  let accessToken: String
  var session = URLSession.shared

  struct HTTPError: Error { let status: Int }

  static func uploadBody(name: String, contents: Data, boundary: String) -> Data {
    var body = Data()
    body.append(
      Data(
        "--\(boundary)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{\"name\":\"\(name)\",\"parents\":[\"appDataFolder\"]}\r\n--\(boundary)\r\nContent-Type: application/octet-stream\r\n\r\n"
          .utf8))
    body.append(contents)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    return body
  }

  func upload(name: String, contents: Data) async throws {
    let boundary = "cacao-\(newId())"
    var request = URLRequest(
      url: googleURL("https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart"))
    request.httpMethod = "POST"
    request.setValue(
      "multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = Self.uploadBody(name: name, contents: contents, boundary: boundary)
    _ = try await send(request)
  }

  /// Newest first.
  func list() async throws -> [DriveFile] {
    struct Page: Decodable { let files: [DriveFile] }
    let url = googleURL(
      "https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&orderBy=createdTime%20desc&pageSize=100&fields=files(id,name,createdTime)"
    )
    return try JSONDecoder().decode(Page.self, from: await send(URLRequest(url: url))).files
  }

  func download(_ file: DriveFile) async throws -> Data {
    try await send(
      URLRequest(url: fileURL(file).appending(queryItems: [.init(name: "alt", value: "media")])))
  }

  func prune(keep: Int) async throws {
    for file in try await list().dropFirst(keep) {
      var request = URLRequest(url: fileURL(file))
      request.httpMethod = "DELETE"
      _ = try await send(request)
    }
  }

  private func fileURL(_ file: DriveFile) -> URL {
    googleURL("https://www.googleapis.com/drive/v3/files").appending(path: file.id)
  }

  private func send(_ request: URLRequest) async throws -> Data {
    var request = request
    request.timeoutInterval = 60
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    let (data, response) = try await session.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else { throw HTTPError(status: status) }
    return data
  }
}
