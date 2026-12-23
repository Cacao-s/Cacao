import SwiftUI
import Testing
import UIKit

@testable import Cacao

/// Every screen in every theme against SnapshotTests/Images. RECORD=1 rewrites the images.
@MainActor
struct SnapshotTests {
  private static let images = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "Images")
  private static let record = ProcessInfo.processInfo.environment["RECORD"] == "1"
  private static let clock = AppClock(
    now: { Date(timeIntervalSince1970: 1_798_000_000) }, timeZone: TimeZone(identifier: "UTC")!)

  @Test(arguments: Theme.all.map(\.id), Demo.screens)
  func screen(theme: String, screen: String) async throws {
    let language = theme == Theme.marshmallow.id || theme == Theme.starryGold.id ? "en" : "zh-Hant"
    let model = Demo.model(
      screen: screen, theme: theme, language: language, clock: Self.clock)
    let image = try await render(RootView(model: model), dark: model.theme.dark)
    let file = Self.images.appending(path: "\(theme)-\(screen).png")
    guard !Self.record else {
      try FileManager.default.createDirectory(at: Self.images, withIntermediateDirectories: true)
      try image.pngData()!.write(to: file)
      return
    }
    let expected = try #require(UIImage(contentsOfFile: file.path), "No image yet: \(file.path)")
    let difference = try Self.difference(image, expected)
    if difference > 0.002 {
      let actual = FileManager.default.temporaryDirectory.appending(path: file.lastPathComponent)
      try image.pngData()!.write(to: actual)
      Issue.record("\(difference * 100)% of pixels changed; now: \(actual.path)")
    }
  }

  private func render(_ view: some View, dark: Bool) async throws -> UIImage {
    let scene = try #require(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.overrideUserInterfaceStyle = dark ? .dark : .light
    window.rootViewController = UIHostingController(rootView: view)
    window.windowLevel = .alert
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    UIView.setAnimationsEnabled(false)
    try await Task.sleep(for: .milliseconds(1500))
    window.endEditing(true)
    try await Task.sleep(for: .milliseconds(500))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
  }

  private static func difference(_ a: UIImage, _ b: UIImage) throws -> Double {
    let (left, right) = (try pixels(a), try pixels(b))
    guard left.count == right.count else { return 1 }
    var changed = 0
    for index in stride(from: 0, to: left.count, by: 4)
    where (0..<3).contains(where: { abs(Int(left[index + $0]) - Int(right[index + $0])) > 24 }) {
      changed += 1
    }
    return Double(changed) / Double(left.count / 4)
  }

  private static func pixels(_ image: UIImage) throws -> [UInt8] {
    let source = try #require(image.cgImage)
    var bytes = [UInt8](repeating: 0, count: source.width * source.height * 4)
    let context = try #require(
      CGContext(
        data: &bytes, width: source.width, height: source.height, bitsPerComponent: 8,
        bytesPerRow: source.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
    return bytes
  }
}
