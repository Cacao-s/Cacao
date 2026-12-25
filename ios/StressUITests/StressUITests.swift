import XCTest

/// Every screen with a family that has used the app for ten years. Skipped unless docs/scripts/stress-ios.sh runs it:
/// that puts the family in, adds a monitor of the main thread, and cuts its log by the marks written here.
@MainActor
final class StressUITests: XCTestCase {
  private let environment = ProcessInfo.processInfo.environment
  private var app: XCUIApplication!
  private var marks: FileHandle?

  override func setUp() async throws {
    try XCTSkipUnless(environment["STRESS_OUT"] != nil, "Run docs/scripts/stress-ios.sh.")
    continueAfterFailure = false
    let path = environment["STRESS_OUT"]! + "/marks.tsv"
    if !FileManager.default.fileExists(atPath: path) {
      FileManager.default.createFile(atPath: path, contents: nil)
    }
    marks = FileHandle(forWritingAtPath: path)
    try marks?.seekToEnd()
  }

  func test1Parent() {
    launch()
    signIn()
    phase("parent: overview") { open("child_row_Ann", then: "overview_history") }
    phase("parent: savings history") { open("overview_history") }
    phase("parent: savings history, scroll") { scroll(12) }
    back()
    phase("parent: wallet history") { open("overview_wallet_history", then: "wallet_balance") }
    phase("parent: wallet history, scroll") { scroll(12) }
    back()
    phase("parent: goals") { open("overview_goals") }
    phase("parent: goals, scroll") { scroll(6) }
    back()
    phase("parent: growth") { open("overview_growth", then: "growth_saved") }
    back()
    phase("parent: save an income") {
      open("overview_income", then: "income_amount")
      type("50", in: "income_amount")
      element("income_save").tap()
      XCTAssertTrue(element("overview_history").waitForExistence(timeout: 30))
    }
    back()
    phase("parent: all tasks") { open("parent_tasks") }
    back()
    phase("parent: idle", settle: 8) {}
  }

  func test2Child() {
    launch()
    phase("child: home") { open("member_Ben", then: "tile_wallet") }
    phase("child: tasks") { open("tile_tasks", then: "child_propose_title") }
    phase("child: tasks, type") { type("Feed the cat", in: "child_propose_title") }
    phase("child: tasks, save") { element("child_propose_save").tap() }
    phase("child: tasks, scroll") { scroll(12) }
    back()
    phase("child: wallet") { open("tile_wallet", then: "wallet_balance") }
    phase("child: wallet, save") {
      element("wallet_expense").tap()
      type("5", in: "expense_amount")
      element("expense_save").tap()
      XCTAssertTrue(element("wallet_expense").waitForExistence(timeout: 30))
    }
    back()
    phase("child: goals") { open("tile_goals") }
    back()
    phase("child: in and out of the wallet 8 times") {
      for _ in 0..<8 {
        open("tile_wallet", then: "wallet_balance")
        back()
      }
    }
    phase("child: idle", settle: 8) {}
  }

  private func signIn() {
    open("member_Mom", then: "pin_key_1")
    phase("parent: PIN and home") {
      for digit in "1234" { element("pin_key_\(digit)").tap() }
      XCTAssertTrue(element("child_row_Ann").waitForExistence(timeout: 30))
    }
  }

  private func launch() {
    app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)"]
    app.launchEnvironment = [
      "DYLD_INSERT_LIBRARIES": environment["STRESS_DYLIB"] ?? "",
      "STALLMON_OUT": environment["STRESS_OUT"]! + "/stallmon.tsv",
      "STALLMON_APP": "Cacao",
    ]
    phase("launch", settle: 3) { app.launch() }
  }

  private func element(_ id: String) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: id).firstMatch
  }

  private func open(_ id: String, then next: String = "page_title") {
    XCTAssertTrue(element(id).waitForExistence(timeout: 30), id)
    element(id).tap()
    XCTAssertTrue(element(next).waitForExistence(timeout: 60), next)
  }

  private func type(_ text: String, in id: String) {
    element(id).tap()
    app.typeText(text)
  }

  private func scroll(_ times: Int) {
    for _ in 0..<times { app.swipeUp(velocity: .fast) }
  }

  private func back() {
    app.navigationBars.buttons.firstMatch.tap()
    sleep(1)
  }

  private func phase(_ name: String, settle: UInt32 = 1, _ body: () -> Void) {
    mark(name, "begin")
    body()
    sleep(settle)
    mark(name, "end")
  }

  private func mark(_ name: String, _ edge: String) {
    marks?.write(Data("\(Date().timeIntervalSince1970)\t\(name)\t\(edge)\n".utf8))
  }
}
