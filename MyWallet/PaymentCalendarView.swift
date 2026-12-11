import SwiftUI

private struct CalendarPayment: Identifiable {
    let id: String
    let recordID: UUID
    let name: String
    let amount: Double
    let date: Date
    let category: String
}

struct PaymentCalendarView: View {
    let mode: AppAccountMode
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth = Date()
    @State private var selectedDate = Date()
    @State private var payments: [CalendarPayment] = []
    @State private var errorMessage: String?
    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        monthHeader
                        weekdayHeader
                        calendarGrid
                        selectedDayPayments
                    }
                    .padding(20)
                }
            }
            .navigationTitle(mode == .personal ? "Bireysel Takvim" : "Ticari Takvim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
            .task { loadPayments() }
            .onReceive(NotificationCenter.default.publisher(for: .walletDataChanged)) { _ in loadPayments() }
        }
    }

    private var monthHeader: some View {
        HStack {
            Button { changeMonth(-1) } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 36, height: 36)
                    .background(Color.brandCard)
                    .clipShape(Circle())
            }
            Spacer()
            Text(monthTitle)
                .font(.headline)
                .foregroundStyle(Color.brandText)
            Spacer()
            Button { changeMonth(1) } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 36, height: 36)
                    .background(Color.brandCard)
                    .clipShape(Circle())
            }
        }
        .foregroundStyle(Color.brandSecondary)
    }

    private var weekdayHeader: some View {
        let formatter = DateFormatter()
        formatter.locale = currentAppLocale
        let symbols = reorderedWeekdaySymbols(formatter.shortStandaloneWeekdaySymbols)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol.uppercased())
                    .font(.caption2.bold())
                    .foregroundStyle(Color.brandText.opacity(0.4))
            }
        }
    }

    private var calendarGrid: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(monthCells.enumerated()), id: \.offset) { _, date in
                if let date {
                    dayCell(date)
                } else {
                    Color.clear.frame(height: 46)
                }
            }
        }
        .padding(12)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func dayCell(_ date: Date) -> some View {
        let hasPayment = !payments(on: date).isEmpty
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let today = calendar.isDateInToday(date)

        return Button {
            selectedDate = date
            AppFeedback.selection()
        } label: {
            VStack(spacing: 4) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.subheadline.bold())
                    .foregroundStyle(selected ? Color.brandTextOnAccent : today ? Color.brandSecondary : Color.brandText)
                Circle()
                    .fill(hasPayment ? (selected ? Color.brandTextOnAccent : calendarAccent) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(selected ? Color.brandSecondary : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                if today && !selected {
                    RoundedRectangle(cornerRadius: 10).stroke(Color.brandSecondary.opacity(0.5), lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.appFormatted(dateStyle: .long))
        .accessibilityValue(hasPayment ? appLocalized("Ödeme var") : appLocalized("Ödeme yok"))
    }

    @ViewBuilder
    private var selectedDayPayments: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(selectedDate.appFormatted(dateStyle: .long))
                .font(.subheadline.bold())
                .foregroundStyle(Color.brandText.opacity(0.75))

            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(.red)
            } else if payments(on: selectedDate).isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "calendar.badge.checkmark")
                        .foregroundStyle(Color.brandSecondary)
                    Text(mode == .personal ? "Bu tarih için planlanmış bireysel ödeme yok." : "Bu tarih için planlanmış ticari hareket yok.")
                        .font(.subheadline)
                        .foregroundStyle(Color.brandText.opacity(0.5))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.brandCard)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(payments(on: selectedDate)) { payment in
                    HStack(spacing: 12) {
                        Image(systemName: paymentIcon(for: payment))
                            .foregroundStyle(paymentColor(for: payment))
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ExpenseDisplayName.displayName(payment.name))
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.brandText)
                            Text(payment.category)
                                .font(.caption)
                                .foregroundStyle(Color.brandText.opacity(0.4))
                        }
                        Spacer()
                        MoneyText(amount: payment.amount, fontSize: 14, weight: .semibold, color: paymentColor(for: payment))
                    }
                    .padding(14)
                    .background(Color.brandCard)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 6), count: 7) }

    private var calendarAccent: Color {
        mode == .personal ? .orange : .brandSecondary
    }

    private func paymentColor(for payment: CalendarPayment) -> Color {
        if payment.category == "Ticari Borç" { return Color(red: 0.94, green: 0.38, blue: 0.38) }
        return mode == .personal ? .orange : .brandSecondary
    }

    private func paymentIcon(for payment: CalendarPayment) -> String {
        if payment.category == "Ticari Alacak" { return "arrow.down.circle.fill" }
        if payment.category == "Ticari Borç" { return "arrow.up.circle.fill" }
        return "calendar.badge.exclamationmark"
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = currentAppLocale
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: displayedMonth).capitalized
    }

    private var monthCells: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth),
              let dayRange = calendar.range(of: .day, in: .month, for: displayedMonth)
        else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var result = Array<Date?>(repeating: nil, count: leading)
        result += dayRange.compactMap { day in calendar.date(byAdding: .day, value: day - 1, to: interval.start) }.map(Optional.some)
        return result
    }

    private func reorderedWeekdaySymbols(_ symbols: [String]) -> [String] {
        let offset = max(0, calendar.firstWeekday - 1)
        return Array(symbols[offset...] + symbols[..<offset])
    }

    private func payments(on date: Date) -> [CalendarPayment] {
        payments.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }

    private func changeMonth(_ value: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        displayedMonth = newMonth
        selectedDate = calendar.dateInterval(of: .month, for: newMonth)?.start ?? newMonth
        loadPayments()
        AppFeedback.selection()
    }

    private func loadPayments() {
        do {
            payments = try makePayments(for: displayedMonth)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func makePayments(for month: Date) throws -> [CalendarPayment] {
        let store = WalletStore.shared
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        var result: [CalendarPayment] = []

        func recurringDate(_ configured: Date?) -> Date? {
            guard let configured else { return nil }
            let day = calendar.component(.day, from: configured)
            let range = calendar.range(of: .day, in: .month, for: interval.start) ?? 1..<29
            return calendar.date(byAdding: .day, value: min(day, range.count) - 1, to: interval.start)
        }

        if mode == .personal {
            for item in try store.fixedPayments() {
                guard item.startDate < interval.end, item.endDate == nil || item.endDate! >= interval.start, let date = recurringDate(item.dueDate) else { continue }
                result.append(CalendarPayment(id: "fixed-\(item.id)-\(date.timeIntervalSince1970)", recordID: item.id, name: item.name, amount: item.amount, date: date, category: ExpenseDisplayName.isBill(item.name) ? appLocalized("Faturalar") : appLocalized("Sabit Giderler")))
            }
            for item in try store.installments(referenceDate: interval.start) {
                guard item.startMonth < interval.end, item.remainingInstallments > 0, let date = recurringDate(item.dueDate) else { continue }
                result.append(CalendarPayment(id: "installment-\(item.id)-\(date.timeIntervalSince1970)", recordID: item.id, name: item.name, amount: item.monthlyAmount, date: date, category: appLocalized("Taksitler")))
            }
            for item in try store.loanPayments(referenceDate: interval.start) {
                guard item.startMonth < interval.end, item.remainingInstallments > 0, let date = recurringDate(item.dueDate) else { continue }
                result.append(CalendarPayment(id: "loan-\(item.id)-\(date.timeIntervalSince1970)", recordID: item.id, name: item.name, amount: item.monthlyAmount, date: date, category: appLocalized("Kredi Ödemeleri")))
            }
            for item in try store.oneTimePayments() {
                guard let date = item.dueDate, interval.contains(date) else { continue }
                result.append(CalendarPayment(id: "one-\(item.id)", recordID: item.id, name: item.name, amount: item.amount, date: date, category: appLocalized("Tek Seferlik")))
            }
            for item in try store.exceptionPayments() {
                guard let date = item.dueDate, interval.contains(date) else { continue }
                result.append(CalendarPayment(id: "other-\(item.id)", recordID: item.id, name: item.name, amount: item.amount, date: date, category: appLocalized("Diğer")))
            }
        } else {
            for item in try store.receivables() where !item.isSettled {
                guard let date = item.dueDate, interval.contains(date) else { continue }
                result.append(CalendarPayment(id: "cari-receivable-\(item.id)", recordID: item.id, name: item.counterpartyName, amount: item.remainingAmount, date: date, category: "Ticari Alacak"))
            }
            for item in try store.payables() where !item.isSettled {
                guard let date = item.dueDate, interval.contains(date) else { continue }
                result.append(CalendarPayment(id: "cari-payable-\(item.id)", recordID: item.id, name: item.counterpartyName, amount: item.remainingAmount, date: date, category: "Ticari Borç"))
            }
        }
        return result.sorted { $0.date < $1.date }
    }
}
