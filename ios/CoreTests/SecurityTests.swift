import Foundation
import Testing

struct SecurityTests {
  @Test func pinHashVerifies() {
    let phc = PinHasher.hash("1234")
    #expect(phc.hasPrefix("$argon2id$v=19$m=19456,t=2,p=1$"))
    #expect(PinHasher.verify("1234", against: phc))
    #expect(!PinHasher.verify("1235", against: phc))
    #expect(PinHasher.hash("1234") != phc, "every hash gets its own salt")
    #expect(!PinHasher.verify("1234", against: "not-a-hash"))
  }

  @Test func recoveryCodeAvoidsLookAlikes() {
    for _ in 0..<50 {
      let code = RecoveryCode.generate()
      #expect(code.wholeMatch(of: /[2-9A-HJKMNP-Z]{4}(-[2-9A-HJKMNP-Z]{4}){3}/) != nil)
    }
    #expect(RecoveryCode.normalize(" k7qm-2xrp 9twd-f4hn ") == "K7QM2XRP9TWDF4HN")
  }

  @Test func attemptLimiterWaits() {
    let start = Date(timeIntervalSince1970: 0)
    var state = AttemptState()
    func fail(_ times: Int, at seconds: TimeInterval) -> Int {
      let now = start.addingTimeInterval(seconds)
      for _ in 0..<times { state = AttemptLimiter.onFailure(state, now: now) }
      return AttemptLimiter.remainingSeconds(state, now: now)
    }
    #expect(fail(4, at: 0) == 0)
    #expect(fail(1, at: 0) == 30)
    #expect(AttemptLimiter.remainingSeconds(state, now: start.addingTimeInterval(30)) == 0)
    #expect(fail(4, at: 30) == 0)
    #expect(fail(1, at: 30) == 300)
    #expect(fail(5, at: 400) == 300)
  }
}
