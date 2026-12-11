import Foundation

@MainActor
enum LocalSummaryBuilder {
    static func build(year: Int, month: Int, cycleStartDay: Int) throws -> MonthSummaryResponse {
        let store = WalletStore.shared
        let calendar = Calendar.current
        let startDay = min(max(cycleStartDay, 1), 28)
        guard let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: startDay)),
              let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart)
        else { throw LocalDataError.invalidDateRange }

        let incomes = try store.incomes()
        let fixed = try store.fixedPayments()
        let installments = try store.installments(referenceDate: monthStart)
        let loans = try store.loanPayments(referenceDate: monthStart)
        let oneTime = try store.oneTimePayments()
        let exceptions = try store.exceptionPayments()
        let goals = try store.savingsGoals(referenceDate: monthStart)

        var incomeBreakdown: [BreakdownItem] = []
        var expenseBreakdown: [BreakdownItem] = []
        var upcoming: [UpcomingPaymentItem] = []
        let referenceDate = calendar.date(byAdding: .second, value: -1, to: monthEnd) ?? monthStart
        var currentSalary: IncomeResponse?

        for income in incomes {
            if ["receivable", "extra_irregular", "other"].contains(income.category) {
                guard let date = income.expectedDate, date >= monthStart, date < monthEnd else { continue }
            } else if ["salary", "extra_regular", "extra"].contains(income.category) {
                let started = (income.startDate ?? income.createdAt ?? .distantPast) <= referenceDate
                let active = income.endDate == nil || income.endDate! >= referenceDate
                guard started && active else { continue }
                if income.category == "salary" {
                    if let existing = currentSalary,
                       (existing.startDate ?? existing.createdAt ?? .distantPast) > (income.startDate ?? income.createdAt ?? .distantPast) {
                        continue
                    }
                    currentSalary = income
                    continue
                }
            } else if let date = income.expectedDate, !(date >= monthStart && date < monthEnd) {
                continue
            }
            incomeBreakdown.append(incomeItem(income))
        }
        if let currentSalary { incomeBreakdown.append(incomeItem(currentSalary)) }

        for item in fixed {
            if item.startDate < monthEnd && (item.endDate == nil || item.endDate! >= monthStart) {
                expenseBreakdown.append(BreakdownItem(recordID: item.id, category: "fixed_payment", name: item.name, amount: item.amount, startDate: item.startDate, endDate: item.endDate, dueDate: item.dueDate))
            }
            if let due = recurringDueDate(item.dueDate, calendar: calendar),
               calendar.startOfDay(for: item.startDate) <= due,
               item.endDate == nil || calendar.startOfDay(for: item.endDate!) >= due,
               let payment = upcomingItem(id: item.id, category: "fixed_payment", name: item.name, amount: item.amount, dueDate: due, calendar: calendar) {
                upcoming.append(payment)
            }
        }

        for item in installments {
            if active(start: item.startMonth, count: item.installmentCount, monthStart: monthStart, monthEnd: monthEnd, calendar: calendar) {
                expenseBreakdown.append(BreakdownItem(recordID: item.id, category: "installment", name: item.name, amount: item.monthlyAmount, totalAmount: item.totalAmount, installmentCount: item.installmentCount, interestRate: item.interestRate, remainingInstallments: item.remainingInstallments, startMonth: item.startMonth, dueDate: item.dueDate))
            }
            if let due = recurringDueDate(item.dueDate, calendar: calendar), active(on: due, start: item.startMonth, count: item.installmentCount, calendar: calendar),
               let payment = upcomingItem(id: item.id, category: "installment", name: item.name, amount: item.monthlyAmount, dueDate: due, calendar: calendar) {
                upcoming.append(payment)
            }
        }

        for item in loans {
            if active(start: item.startMonth, count: item.installmentCount, monthStart: monthStart, monthEnd: monthEnd, calendar: calendar) {
                expenseBreakdown.append(BreakdownItem(recordID: item.id, category: "loan_payment", name: item.name, amount: item.monthlyAmount, totalAmount: item.totalDebt, installmentCount: item.installmentCount, remainingInstallments: item.remainingInstallments, startMonth: item.startMonth, dueDate: item.dueDate))
            }
            if let due = recurringDueDate(item.dueDate, calendar: calendar), active(on: due, start: item.startMonth, count: item.installmentCount, calendar: calendar),
               let payment = upcomingItem(id: item.id, category: "loan_payment", name: item.name, amount: item.monthlyAmount, dueDate: due, calendar: calendar) {
                upcoming.append(payment)
            }
        }

        for item in oneTime {
            if item.date >= monthStart && item.date < monthEnd {
                expenseBreakdown.append(BreakdownItem(recordID: item.id, category: "one_time_payment", name: item.name, amount: item.amount, date: item.date, dueDate: item.dueDate))
            }
            if let due = item.dueDate,
               let payment = upcomingItem(id: item.id, category: "one_time_payment", name: item.name, amount: item.amount, dueDate: due, calendar: calendar) {
                upcoming.append(payment)
            }
        }

        for item in exceptions {
            if item.startDate < monthEnd && item.endDate >= monthStart {
                expenseBreakdown.append(BreakdownItem(recordID: item.id, category: "exception", name: item.name, amount: item.amount, startDate: item.startDate, endDate: item.endDate, dueDate: item.dueDate))
            }
            if let due = item.dueDate,
               let payment = upcomingItem(id: item.id, category: "exception", name: item.name, amount: item.amount, dueDate: due, calendar: calendar) {
                upcoming.append(payment)
            }
        }

        var totalSavings = 0.0
        for goal in goals {
            let createdAt = goal.createdAt ?? monthStart
            let createdMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: createdAt)) ?? createdAt
            let monthsPassed = calendar.dateComponents([.month], from: createdMonth, to: monthStart).month ?? 0
            guard monthsPassed >= 0 else { continue }
            if let total = goal.totalTarget, total > 0, goal.monthlyTarget > 0,
               monthsPassed >= Int(ceil(total / goal.monthlyTarget)) { continue }
            expenseBreakdown.append(BreakdownItem(recordID: goal.id, category: "savings_goal", name: goal.name, amount: goal.monthlyTarget, totalTarget: goal.totalTarget, progress: goal.progress))
            totalSavings += goal.monthlyTarget
        }

        let totalIncome = incomeBreakdown.reduce(0) { $0 + $1.amount }
        let totalExpenses = expenseBreakdown.reduce(0) { $0 + $1.amount }
        let overduePayments = overduePayments(
            fixed: fixed,
            installments: installments,
            loans: loans,
            oneTime: oneTime,
            exceptions: exceptions,
            calendar: calendar
        )
        var dates = incomes.compactMap { $0.startDate ?? $0.expectedDate ?? $0.createdAt }
        dates += fixed.map(\.startDate)
        dates += installments.map(\.startMonth)
        dates += loans.map(\.startMonth)
        dates += oneTime.map(\.date)
        dates += exceptions.map(\.startDate)
        dates += goals.compactMap(\.createdAt)

        return MonthSummaryResponse(
            year: year,
            month: month,
            totalIncome: totalIncome,
            totalExpenses: totalExpenses,
            remainingBalance: totalIncome - totalExpenses,
            totalSavings: totalSavings,
            earliestRecordDate: dates.min(),
            upcomingPayments: upcoming.sorted { $0.daysRemaining == $1.daysRemaining ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending : $0.daysRemaining < $1.daysRemaining },
            overduePayments: overduePayments,
            incomeBreakdown: incomeBreakdown,
            expenseBreakdown: expenseBreakdown
        )
    }

    private static func incomeItem(_ income: IncomeResponse) -> BreakdownItem {
        BreakdownItem(recordID: income.id, category: income.category, name: income.name, amount: income.amount, expectedDate: income.expectedDate, startDate: income.startDate, endDate: income.endDate)
    }

    private static func active(start: Date, count: Int, monthStart: Date, monthEnd: Date, calendar: Calendar) -> Bool {
        let normalized = calendar.date(from: calendar.dateComponents([.year, .month], from: start)) ?? start
        guard let end = calendar.date(byAdding: .month, value: count, to: normalized) else { return false }
        return normalized < monthEnd && end > monthStart
    }

    private static func active(on date: Date, start: Date, count: Int, calendar: Calendar) -> Bool {
        let normalized = calendar.startOfDay(for: start)
        guard let end = calendar.date(byAdding: .month, value: count, to: normalized) else { return false }
        return date >= normalized && date < end
    }

    private static func recurringDueDate(_ configured: Date?, calendar: Calendar) -> Date? {
        guard let configured else { return nil }
        let today = calendar.startOfDay(for: Date())
        let firstDue = calendar.startOfDay(for: configured)
        if firstDue >= today { return firstDue }
        let day = calendar.component(.day, from: configured)
        if let current = monthlyDate(day: day, around: today, calendar: calendar), current >= today { return current }
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: today) else { return nil }
        return monthlyDate(day: day, around: nextMonth, calendar: calendar)
    }

    private static func monthlyDate(day: Int, around date: Date, calendar: Calendar) -> Date? {
        let parts = calendar.dateComponents([.year, .month], from: date)
        guard let year = parts.year, let month = parts.month,
              let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: first)
        else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: min(day, range.count)))
    }

    private static func upcomingItem(id: UUID, category: String, name: String, amount: Double, dueDate: Date, calendar: Calendar) -> UpcomingPaymentItem? {
        let today = calendar.startOfDay(for: Date())
        let normalized = calendar.startOfDay(for: dueDate)
        guard let end = calendar.date(byAdding: .day, value: 4, to: today), normalized >= today, normalized < end else { return nil }
        let remaining = calendar.dateComponents([.day], from: today, to: normalized).day ?? 0
        return UpcomingPaymentItem(recordID: id, category: category, name: name, amount: amount, dueDate: normalized, daysRemaining: remaining)
    }

    private static func overduePayments(
        fixed: [FixedPaymentResponse],
        installments: [InstallmentResponse],
        loans: [LoanPaymentResponse],
        oneTime: [OneTimePaymentResponse],
        exceptions: [ExceptionPaymentResponse],
        calendar: Calendar
    ) -> [UpcomingPaymentItem] {
        let today = calendar.startOfDay(for: Date())
        let paidIDs = ExpensePaymentStore.paidIDs()
        var result: [UpcomingPaymentItem] = []

        func append(id: UUID, category: String, name: String, amount: Double, dueDate: Date) {
            let due = calendar.startOfDay(for: dueDate)
            guard due < today, !paidIDs.contains(id) else { return }
            let days = calendar.dateComponents([.day], from: today, to: due).day ?? 0
            result.append(UpcomingPaymentItem(recordID: id, category: category, name: name, amount: amount, dueDate: due, daysRemaining: days))
        }

        for item in fixed {
            guard let configured = item.dueDate,
                  let due = monthlyDate(day: calendar.component(.day, from: configured), around: today, calendar: calendar),
                  due >= calendar.startOfDay(for: configured),
                  item.startDate <= due,
                  item.endDate == nil || item.endDate! >= due
            else { continue }
            append(id: item.id, category: "fixed_payment", name: item.name, amount: item.amount, dueDate: due)
        }

        for item in installments {
            guard let configured = item.dueDate,
                  let due = monthlyDate(day: calendar.component(.day, from: configured), around: today, calendar: calendar),
                  due >= calendar.startOfDay(for: configured),
                  active(on: due, start: item.startMonth, count: item.installmentCount, calendar: calendar)
            else { continue }
            append(id: item.id, category: "installment", name: item.name, amount: item.monthlyAmount, dueDate: due)
        }

        for item in loans {
            guard let configured = item.dueDate,
                  let due = monthlyDate(day: calendar.component(.day, from: configured), around: today, calendar: calendar),
                  due >= calendar.startOfDay(for: configured),
                  active(on: due, start: item.startMonth, count: item.installmentCount, calendar: calendar)
            else { continue }
            append(id: item.id, category: "loan_payment", name: item.name, amount: item.monthlyAmount, dueDate: due)
        }

        for item in oneTime {
            if let due = item.dueDate {
                append(id: item.id, category: "one_time_payment", name: item.name, amount: item.amount, dueDate: due)
            }
        }

        for item in exceptions {
            if let due = item.dueDate {
                append(id: item.id, category: "exception", name: item.name, amount: item.amount, dueDate: due)
            }
        }

        return result.sorted {
            $0.daysRemaining == $1.daysRemaining
                ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                : $0.daysRemaining < $1.daysRemaining
        }
    }
}
