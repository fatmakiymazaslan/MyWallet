import Foundation
import Combine

@MainActor
class SavingsViewModel: ObservableObject {
    @Published var goals: [SavingsGoalResponse] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    var totalMonthlyTarget: Double {
        goals.reduce(0) { $0 + ($1.isSkippedThisMonth ? 0 : $1.monthlyTarget) }
    }

    func loadGoals() async {
        isLoading = true
        errorMessage = nil
        do {
            goals = try WalletStore.shared.savingsGoals()
            applyCurrentMonthSkips()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func addGoal(name: String, monthlyTarget: Double, totalTarget: Double?) async -> Bool {
        isLoading = true
        errorMessage = nil
        do {
            _ = try WalletStore.shared.addSavingsGoal(CreateSavingsGoalRequest(name: name, monthlyTarget: monthlyTarget, totalTarget: totalTarget))
            await loadGoals()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            isLoading = false
            return true
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    func updateGoal(id: UUID, name: String, monthlyTarget: Double, totalTarget: Double?) async -> Bool {
        do {
            _ = try WalletStore.shared.updateSavingsGoal(id: id, value: CreateSavingsGoalRequest(name: name, monthlyTarget: monthlyTarget, totalTarget: totalTarget))
            await loadGoals()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteGoal(id: UUID) async {
        do {
            try WalletStore.shared.delete(.savingsGoal, id: id)
            goals.removeAll { $0.id == id }
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleSkipThisMonth(goal: SavingsGoalResponse) async {
        SavingsSkipStore.setSkipped(!goal.isSkippedThisMonth, goalID: goal.id, goalName: goal.name)
        applyCurrentMonthSkips()
        NotificationCenter.default.post(name: .walletDataChanged, object: nil)
    }

    private func applyCurrentMonthSkips() {
        goals = goals.map { goal in
            var updated = goal
            updated.isSkippedThisMonth = SavingsSkipStore.isSkipped(goalID: goal.id)
            return updated
        }
    }
}
