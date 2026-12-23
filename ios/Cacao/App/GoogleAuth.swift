import AuthenticationServices
import CryptoKit
import UIKit

/// OAuth 2.0 for native apps (PKCE) in the system browser sheet; only the hidden app folder scope.
@MainActor
final class GoogleAuth: NSObject {
  enum Failure: Error { case notConfigured, cancelled, needsSignIn, rejected }

  private static let scope = "https://www.googleapis.com/auth/drive.appdata"
  private static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!

  private let clientId = Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? ""
  private let keychain = KeychainItem(account: "google_refresh_token")
  private var access: (token: String, expires: Date)?
  private var session: ASWebAuthenticationSession?

  private var scheme: String {
    "com.googleusercontent.apps."
      + clientId.replacing(".apps.googleusercontent.com", with: "")
  }
  private var redirect: String { "\(scheme):/oauth2redirect" }

  func signOut() {
    access = nil
    keychain.value = nil
  }

  func forgetAccessToken() { access = nil }

  func accessToken(interactive: Bool) async throws -> String {
    guard !clientId.isEmpty else { throw Failure.notConfigured }
    if let access, access.expires > Date() { return access.token }
    if let refresh = keychain.value {
      do {
        return try await exchange(["grant_type": "refresh_token", "refresh_token": refresh])
      } catch Failure.rejected {
        signOut()
      }
    }
    guard interactive else { throw Failure.needsSignIn }
    let verifier = Self.randomToken()
    let code = try await authorize(verifier: verifier)
    return try await exchange([
      "grant_type": "authorization_code", "code": code, "code_verifier": verifier,
      "redirect_uri": redirect,
    ])
  }

  private func authorize(verifier: String) async throws -> String {
    let state = Self.randomToken()
    let challenge = Self.urlSafe(Data(SHA256.hash(data: Data(verifier.utf8))))
    var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    components.queryItems = [
      URLQueryItem(name: "client_id", value: clientId),
      URLQueryItem(name: "redirect_uri", value: redirect),
      URLQueryItem(name: "response_type", value: "code"),
      URLQueryItem(name: "scope", value: Self.scope),
      URLQueryItem(name: "state", value: state),
      URLQueryItem(name: "code_challenge", value: challenge),
      URLQueryItem(name: "code_challenge_method", value: "S256"),
    ]
    let callback = try await present(components.url!)
    let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
    guard item("state") == state, let code = item("code") else { throw Failure.cancelled }
    return code
  }

  private func present(_ url: URL) async throws -> URL {
    defer { session = nil }
    return try await withCheckedThrowingContinuation { continuation in
      let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) {
        @Sendable callback, error in
        if let callback {
          continuation.resume(returning: callback)
        } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
          continuation.resume(throwing: Failure.cancelled)
        } else {
          continuation.resume(throwing: error ?? Failure.cancelled)
        }
      }
      session.presentationContextProvider = self
      self.session = session
      session.start()
    }
  }

  private func exchange(_ parameters: [String: String]) async throws -> String {
    struct Reply: Decodable {
      let accessToken: String
      let expiresIn: Double
      let refreshToken: String?
    }
    var form = URLComponents()
    form.queryItems = parameters.merging(["client_id": clientId]) { a, _ in a }
      .map { URLQueryItem(name: $0.key, value: $0.value) }
    var request = URLRequest(url: Self.tokenURL)
    request.httpMethod = "POST"
    request.setValue(
      "application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data(
      (form.percentEncodedQuery ?? "").replacing("+", with: "%2B").utf8)
    let (data, response) = try await URLSession.shared.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    if status == 400 || status == 401 { throw Failure.rejected }
    guard status == 200 else { throw DriveClient.HTTPError(status: status) }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let reply = try decoder.decode(Reply.self, from: data)
    access = (reply.accessToken, Date().addingTimeInterval(reply.expiresIn - 60))
    if let refresh = reply.refreshToken { keychain.value = refresh }
    return reply.accessToken
  }

  private static func randomToken() -> String { urlSafe(Argon2.randomBytes(32)) }

  private static func urlSafe(_ data: Data) -> String {
    data.unpaddedBase64.replacing("+", with: "-").replacing("/", with: "_")
  }
}

extension GoogleAuth: ASWebAuthenticationPresentationContextProviding {
  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
      ?? ASPresentationAnchor()
  }
}

struct KeychainItem {
  let account: String

  private var query: [CFString: Any] {
    [
      kSecClass: kSecClassGenericPassword, kSecAttrService: "com.zeyanlin.cacao",
      kSecAttrAccount: account,
    ]
  }

  var value: String? {
    get {
      var result: CFTypeRef?
      let search = query.merging([kSecReturnData: true]) { a, _ in a }
      guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
        let data = result as? Data
      else { return nil }
      return String(decoding: data, as: UTF8.self)
    }
    nonmutating set {
      SecItemDelete(query as CFDictionary)
      guard let newValue else { return }
      let item = query.merging([
        kSecValueData: Data(newValue.utf8),
        kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      ]) { a, _ in a }
      SecItemAdd(item as CFDictionary, nil)
    }
  }
}
