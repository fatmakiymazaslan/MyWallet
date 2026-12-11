import Foundation
import Combine

struct MonthlyTrendPoint: Identifiable {
    let month: Date
    let income: Double
    let expense: Double

    var id: Date { month }
}

@MainActor
class HomeViewModel: ObservableObject {
    @Published var summary: MonthSummaryResponse?
    @Published var monthlyTrends: [MonthlyTrendPoint] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func loadSummary(year: Int, month: Int, cycleStartDay: Int) async {
        isLoading = true
        errorMessage = nil
        do {
            var loadedSummary = try LocalSummaryBuilder.build(year: year, month: month, cycleStartDay: cycleStartDay)
            applyLocalSavingsSkips(to: &loadedSummary)
            applyLocalPaidExpenses(to: &loadedSummary)
            summary = loadedSummary
            monthlyTrends = try loadMonthlyTrends(endingYear: year, month: month, cycleStartDay: cycleStartDay)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadMonthlyTrends(endingYear year: Int, month: Int, cycleStartDay: Int) throws -> [MonthlyTrendPoint] {
        let calendar = Calendar.current
        guard let selectedMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else {
            return []
        }

        return try (-11...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .month, value: offset, to: selectedMonth) else { return nil }
            let pointYear = calendar.component(.year, from: date)
            let pointMonth = calendar.component(.month, from: date)
            var monthSummary = try LocalSummaryBuilder.build(year: pointYear, month: pointMonth, cycleStartDay: cycleStartDay)
            applyLocalSavingsSkips(to: &monthSummary)
            return MonthlyTrendPoint(month: date, income: monthSummary.totalIncome, expense: monthSummary.totalExpenses)
        }
    }

    private func applyLocalSavingsSkips(to summary: inout MonthSummaryResponse) {
        let monthKey = String(format: "%04d-%02d", summary.year, summary.month)
        let skippedNames = SavingsSkipStore.skippedNames(for: monthKey)
        guard !skippedNames.isEmpty else { return }

        let skippedAmount = summary.expenseBreakdown
            .filter { $0.category == "savings_goal" && skippedNames.contains($0.name) }
            .reduce(0) { $0 + $1.amount }

        guard skippedAmount > 0 else { return }
        summary.expenseBreakdown.removeAll { $0.category == "savings_goal" && skippedNames.contains($0.name) }
        summary.totalSavings = max(0, summary.totalSavings - skippedAmount)
        summary.totalExpenses = max(0, summary.totalExpenses - skippedAmount)
        summary.remainingBalance += skippedAmount
    }

    private func applyLocalPaidExpenses(to summary: inout MonthSummaryResponse) {
        let monthKey = String(format: "%04d-%02d", summary.year, summary.month)
        let paidIDs = ExpensePaymentStore.paidIDs(for: monthKey)
        guard !paidIDs.isEmpty else { return }

        summary.upcomingPayments?.removeAll { payment in
            guard let recordID = payment.recordID else { return false }
            return paidIDs.contains(recordID)
        }
        summary.overduePayments?.removeAll { payment in
            guard let recordID = payment.recordID else { return false }
            return paidIDs.contains(recordID)
        }
    }
}
