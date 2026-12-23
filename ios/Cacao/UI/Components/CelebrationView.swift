import AVFoundation
import Lottie
import SwiftUI

struct CelebrationView: View {
  private static let confettiOut = 0.56

  @Environment(AppModel.self) private var model
  @Environment(\.theme) private var theme
  @Environment(\.strings) private var strings
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var player: AVAudioPlayer?
  @State private var shown = false
  let celebration: Celebration

  var body: some View {
    ZStack {
      Color.black.opacity(0.5).ignoresSafeArea()
      VStack(spacing: 14) {
        LottieView(animation: .named("celebrate"))
          .playbackMode(
            reduceMotion
              ? .paused(at: .progress(Self.confettiOut))
              : .playing(.fromProgress(0, toProgress: Self.confettiOut, loopMode: .playOnce))
          )
          .frame(width: 190, height: 190)
          .accessibilityHidden(true)
        Text(title)
          .font(theme.display(26))
          .foregroundStyle(theme.colors.onSurface)
          .multilineTextAlignment(.center)
          .accessibilityAddTraits(.isHeader)
        Text(message)
          .font(.body)
          .foregroundStyle(theme.colors.muted)
          .multilineTextAlignment(.center)
        Button(strings(.celebrateOk)) { model.celebration = nil }
          .buttonStyle(.filled)
          .padding(.top, 6)
          .accessibilityIdentifier("celebrate_ok")
      }
      .padding(24)
      .card(fill: theme.colors.background, radius: theme.shape.radius * 1.3)
      .padding(28)
      .scaleEffect(shown || reduceMotion ? 1 : 0.9)
      .animation(.spring(duration: 0.4, bounce: 0.3), value: shown)
    }
    .accessibilityAddTraits(.isModal)
    .sensoryFeedback(.success, trigger: shown)
    .onAppear {
      shown = true
      play()
    }
  }

  private var title: String {
    switch celebration {
    case .goalReached(let name): strings(.celebrateGoalTitle, name)
    case .taskDone(let name, _): strings(.celebrateTaskTitle, name)
    }
  }

  private var message: String {
    switch celebration {
    case .goalReached: strings(.celebrateGoalBody)
    case .taskDone(_, let reward): strings(.celebrateTaskBody, money(reward))
    }
  }

  private func play() {
    guard model.soundOn, let url = Bundle.main.url(forResource: "celebrate", withExtension: "wav")
    else { return }
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    player = try? AVAudioPlayer(contentsOf: url)
    player?.volume = 0.8
    player?.play()
  }
}
