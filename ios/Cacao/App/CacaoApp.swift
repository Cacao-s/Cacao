import SwiftUI

@main
struct CacaoApp: App {
  #if DEBUG
    @State private var model = Demo.launchModel() ?? AppModel()
  #else
    @State private var model = AppModel()
  #endif
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      RootView(model: model)
    }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .active: model.didBecomeActive()
      case .background: model.didEnterBackground()
      default: break
      }
    }
  }
}
