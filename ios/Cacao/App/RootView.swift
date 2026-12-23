import SwiftUI

struct RootView: View {
  @Bindable var model: AppModel

  var body: some View {
    NavigationStack(path: $model.path) {
      Group {
        if model.onboarding { OnboardingView() } else { SelectUserView() }
      }
      .navigationDestination(for: Screen.self) { ScreenView(screen: $0) }
    }
    .overlay {
      if let celebration = model.celebration {
        CelebrationView(celebration: celebration).transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.2), value: model.celebration)
    .background(model.theme.colors.background.ignoresSafeArea())
    .environment(model)
    .environment(\.theme, model.theme)
    .environment(\.strings, model.strings)
    .environment(\.locale, model.strings.locale)
    .preferredColorScheme(model.theme.dark ? .dark : .light)
    .tint(model.theme.colors.primary)
  }
}

private struct ScreenView: View {
  let screen: Screen

  var body: some View {
    switch screen {
    case .pin(let purpose): PinView(purpose: purpose)
    case .forgotPin(let parent): ForgotPinView(parentId: parent)
    case .parentHome(let parent): ParentHomeView(parentId: parent)
    case .childOverview(let parent, let child): ChildOverviewView(parentId: parent, childId: child)
    case .addIncome(let parent, let child): AddIncomeView(parentId: parent, childId: child)
    case .payout(let parent, let child): PayoutView(parentId: parent, childId: child)
    case .ledger(let parent, let child): LedgerView(parentId: parent, childId: child)
    case .allowance(let parent, let child): AllowanceView(parentId: parent, childId: child)
    case .tasks(let parent, let child): TasksView(parentId: parent, childId: child)
    case .newTask(let parent, let child): NewTaskView(parentId: parent, childId: child)
    case .settings(let parent): SettingsView(parentId: parent)
    case .family(let parent): FamilyView(parentId: parent)
    case .backup: BackupView()
    case .childHome(let child): ChildHomeView(childId: child)
    case .childPassword(let child): ChildPasswordView(childId: child)
    case .childTasks(let child): ChildTasksView(childId: child)
    case .goals(let child, let parent): GoalsView(childId: child, parentId: parent)
    case .goalDetail(let child, let goal, let parent):
      GoalDetailView(childId: child, goalId: goal, parentId: parent)
    case .newGoal(let child, let parent): NewGoalView(childId: child, parentId: parent)
    case .wallet(let child, let parent): WalletView(childId: child, parentId: parent)
    case .growth(let child, let parent): GrowthView(childId: child, parentId: parent)
    }
  }
}
