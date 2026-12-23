import Foundation

struct AttemptState: Equatable, Sendable {
  var failures = 0
  var lockedUntil = Date.distantPast
}

enum AttemptLimiter {
  static func onFailure(_ state: AttemptState, now: Date) -> AttemptState {
    let failures = state.failures + 1
    let wait: TimeInterval = failures % 5 != 0 ? 0 : failures == 5 ? 30 : 300
    return AttemptState(
      failures: failures,
      lockedUntil: wait > 0 ? now.addingTimeInterval(wait) : state.lockedUntil)
  }

  static func remainingSeconds(_ state: AttemptState, now: Date) -> Int {
    max(0, Int(state.lockedUntil.timeIntervalSince(now).rounded(.up)))
  }
}
