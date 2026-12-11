import Foundation
import Combine

@MainActor
class IncomeViewModel: ObservableObject {
    @Published var incomes: [IncomeResponse] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    func loadIncomes() async {
        isLoading = true
        errorMessage = nil
        do {
            let loaded = try WalletStore.shared.incomes()
            incomes = loaded.sorted { displayDate(for: $0) > displayDate(for: $1) }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    func addIncome(name: String, amount: Double, category: String, expectedDate: Date? = nil, startDate: Date? = nil, endDate: Date? = nil) async -> Bool {
        do {
            _ = try WalletStore.shared.addIncome(CreateIncomeRequest(name: name, amount: amount, category: category, expectedDate: expectedDate, startDate: startDate, endDate: endDate))
            await loadIncomes()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateIncome(id: UUID, name: String, amount: Double, category: String, expectedDate: Date? = nil, startDate: Date? = nil, endDate: Date? = nil) async -> Bool {
        do {
            _ = try WalletStore.shared.updateIncome(id: id, value: CreateIncomeRequest(name: name, amount: amount, category: category, expectedDate: expectedDate, startDate: startDate, endDate: endDate))
            await loadIncomes()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
    
    func deleteIncome(id: UUID) async {
        do {
            try WalletStore.shared.delete(.income, id: id)
            incomes.removeAll { $0.id == id }
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    func incomes(for category: String) -> [IncomeResponse] {
        incomes.filter {
            if category == "extra_regular" {
                return $0.category == "extra_regular" || $0.category == "extra"
            }
            if category == "other" {
                return $0.category == "other" || $0.category == "extra_irregular"
            }
            return $0.category == category
        }
    }

    func currentSalaryAmount(referenceDate: Date = Date()) -> Double {
        currentSalary(referenceDate: referenceDate)?.amount ?? 0
    }

    func currentSalary(referenceDate: Date = Date()) -> IncomeResponse? {
        incomes(for: "salary")
            .filter { isActive($0, on: referenceDate) }
            .max { displayDate(for: $0) < displayDate(for: $1) }
    }

    private func displayDate(for income: IncomeResponse) -> Date {
        income.expectedDate ?? income.startDate ?? .distantPast
    }

    private func isActive(_ income: IncomeResponse, on date: Date) -> Bool {
        let started = (income.startDate ?? .distantPast) <= date
        let notEnded = income.endDate == nil || income.endDate! >= date
        return started && notEnded
    }
}
