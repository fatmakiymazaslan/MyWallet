import SwiftUI

struct ExpenseView: View {
    @StateObject private var viewModel = ExpenseViewModel()
    @State private var addingCategory: ExpenseCategory?
    @State private var paidExpenseIDs = ExpensePaymentStore.paidIDs()
    
    // Düzenlenmek üzere seçilen öğeyi tutacak state (Polimorfik yapı için genel bir kimlik veya enum da seçilebilir, pratiklik için ID ve kategori üzerinden yürüyoruz)
    @State private var selectedItem: SelectedEditItem?
    
    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                
                if viewModel.isLoading {
                    ProgressView().tint(.brandText)
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            if let error = viewModel.errorMessage {
                                Text(error)
                                    .font(.footnote)
                                    .foregroundColor(.red.opacity(0.9))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            
                            ForEach(ExpenseCategory.allCases) { category in
                                categorySection(category: category)
                            }
                        }
                        .padding(20)
                    }
                }
            }
        }
        .task {
            await viewModel.loadAll()
            paidExpenseIDs = ExpensePaymentStore.paidIDs()
        }
        .onReceive(NotificationCenter.default.publisher(for: .expensePaymentStatusChanged)) { _ in
            paidExpenseIDs = ExpensePaymentStore.paidIDs()
        }
        // Hem ekleme hem düzenleme için aynı sheet'i kullanıyoruz
        .sheet(item: $addingCategory) { category in
            AddExpenseSheet(viewModel: viewModel, category: category, editItem: nil)
        }
        .sheet(item: $selectedItem) { item in
            AddExpenseSheet(viewModel: viewModel, category: item.category, editItem: item)
        }
    }
    
    @ViewBuilder
    private func categorySection(category: ExpenseCategory) -> some View {
        let total = viewModel.monthlyTotal(for: category)
        
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: category.icon)
                        .foregroundColor(.orange)
                    Text(category.title)
                        .font(.headline)
                        .foregroundColor(.brandText)
                }
                Spacer()
                if total > 0 {
                    MoneyText(amount: total, fontSize: 15, color: .orange)
                }
            }
            
            categoryItems(category: category)
            
            Button(action: { addingCategory = category }) {
                HStack {
                    Image(systemName: "plus")
                    Text("Ekle")
                }
                .font(.footnote.bold())
                .foregroundColor(.orange)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.12))
                .cornerRadius(10)
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }
    
    @ViewBuilder
    private func categoryItems(category: ExpenseCategory) -> some View {
        let items = expenseItems(for: category)
        if !items.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(items.prefix(2))) { item in
                    expenseRow(
                        item: item,
                        isPaid: paidExpenseIDs.contains(item.id),
                        onTogglePaid: { togglePaid(item.id) },
                        onTap: { selectedItem = item.editItem }
                    )
                }
            }
        } else {
            Text("Henüz kayıt yok")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.35))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
        }

        if items.count > 2 {
            NavigationLink {
                AllExpenseItemsView(
                    title: category.title,
                    items: items,
                    paidExpenseIDs: $paidExpenseIDs,
                    onSelect: { item in selectedItem = item.editItem }
                )
            } label: {
                    HStack {
                        Text("Daha Fazlası")
                        Spacer()
                        Image(systemName: "chevron.right.circle.fill")
                    }
                .font(.footnote.bold())
                .foregroundColor(.orange)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Color.orange.opacity(0.10))
                .cornerRadius(10)
            }
        }
    }

    private func expenseItems(for category: ExpenseCategory) -> [ExpenseListItem] {
        switch category {
        case .fixed:
            return viewModel.fixedPayments
                .filter { !ExpenseDisplayName.isBill($0.name) }
                .map { item in
                    ExpenseListItem(
                        id: item.id,
                        title: item.name,
                        subtitle: expenseSubtitle(dateRangeText(from: item.startDate, to: item.endDate), dueDate: item.dueDate),
                        amount: item.amount,
                        editItem: SelectedEditItem(
                            id: item.id,
                            category: .fixed,
                            name: item.name,
                            amount: item.amount,
                            startDate: item.startDate,
                            endDate: item.endDate,
                            dueDate: item.dueDate
                        )
                    )
                }
        case .bill:
            return viewModel.currentBillPayments
                .map { item in
                    let displayName = ExpenseDisplayName.displayName(item.name)
                    return ExpenseListItem(
                        id: item.id,
                        title: displayName,
                        subtitle: expenseSubtitle(nil, dueDate: item.dueDate),
                        amount: item.amount,
                        editItem: SelectedEditItem(
                            id: item.id,
                            category: .bill,
                            name: displayName,
                            amount: item.amount,
                            startDate: item.startDate,
                            endDate: item.endDate,
                            dueDate: item.dueDate
                        )
                    )
                }
        case .installment:
            return viewModel.installments.map { item in
                ExpenseListItem(
                    id: item.id,
                    title: item.name,
                    subtitle: expenseSubtitle(
                        item.interestRate == nil
                            ? appLocalized("%lld/%lld taksit kaldı", item.remainingInstallments, item.installmentCount)
                            : appLocalized("Faizli • %lld/%lld taksit kaldı", item.remainingInstallments, item.installmentCount),
                        dueDate: item.dueDate
                    ),
                    amount: item.monthlyAmount,
                    editItem: SelectedEditItem(
                        id: item.id,
                        category: .installment,
                        name: item.name,
                        amount: item.monthlyAmount,
                        totalAmount: item.totalAmount,
                        installmentCount: item.installmentCount,
                        startMonth: item.startMonth,
                        interestRate: item.interestRate,
                        dueDate: item.dueDate
                    )
                )
            }
        case .loan:
            return viewModel.loanPayments.map { item in
                ExpenseListItem(
                    id: item.id,
                    title: item.name,
                    subtitle: appLocalized("Kalan borç:"),
                    subtitleAmount: item.remainingDebt,
                    amount: item.monthlyAmount,
                    editItem: SelectedEditItem(
                        id: item.id,
                        category: .loan,
                        name: item.name,
                        amount: item.monthlyAmount,
                        totalAmount: item.totalDebt,
                        installmentCount: item.installmentCount,
                        startMonth: item.startMonth,
                        dueDate: item.dueDate
                    )
                )
            }
        case .oneTime:
            return viewModel.oneTimePayments.map { item in
                ExpenseListItem(
                    id: item.id,
                    title: item.name,
                    subtitle: expenseSubtitle(item.date.appFormatted(), dueDate: item.dueDate),
                    amount: item.amount,
                    editItem: SelectedEditItem(id: item.id, category: .oneTime, name: item.name, amount: item.amount, date: item.date, dueDate: item.dueDate)
                )
            }
        case .exception:
            return viewModel.exceptionPayments.map { item in
                ExpenseListItem(
                    id: item.id,
                    title: item.name,
                    subtitle: expenseSubtitle(dateRangeText(from: item.startDate, to: item.endDate), dueDate: item.dueDate),
                    amount: item.amount,
                    editItem: SelectedEditItem(
                        id: item.id,
                        category: .exception,
                        name: item.name,
                        amount: item.amount,
                        startDate: item.startDate,
                        endDate: item.endDate,
                        dueDate: item.dueDate
                    )
                )
            }
        }
    }
    
    private func expenseRow(
        item: ExpenseListItem,
        isPaid: Bool,
        onTogglePaid: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 7) {
            Button(action: onTap) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .foregroundColor(.brandText.opacity(isPaid ? 0.5 : 0.85))
                            .font(.subheadline)
                            .strikethrough(isPaid, color: .brandText.opacity(0.45))
                        if let subtitle = item.subtitle {
                            if let subtitleAmount = item.subtitleAmount {
                                HStack(spacing: 3) {
                                    Text(subtitle)
                                        .font(.caption2)
                                        .foregroundColor(.brandText.opacity(0.4))
                                    MoneyText(amount: subtitleAmount, fontSize: 11, weight: .semibold, color: .brandText.opacity(0.4))
                                }
                            } else {
                                Text(subtitle)
                                    .font(.caption2)
                                    .foregroundColor(.brandText.opacity(0.4))
                            }
                        }
                    }
                    Spacer()
                    MoneyText(
                        amount: item.amount,
                        fontSize: 15,
                        weight: .semibold,
                        color: .brandText
                    )
                }
            }
            .buttonStyle(.plain)

            HStack {
                Button(action: onTogglePaid) {
                    Label("Bu ay ödendi", systemImage: isPaid ? "checkmark.circle.fill" : "circle")
                        .font(.caption2.bold())
                        .foregroundColor(isPaid ? .brandSecondary : Color.brandText.opacity(0.4))
                }
                .buttonStyle(.plain)

                Spacer()
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(Color.brandBackground.opacity(0.4))
        .cornerRadius(8)
    }

    private func togglePaid(_ expenseID: UUID) {
        let paid = !paidExpenseIDs.contains(expenseID)
        ExpensePaymentStore.setPaid(paid, expenseID: expenseID)
        paidExpenseIDs = ExpensePaymentStore.paidIDs()
        AppFeedback.selection()
    }
    
    private func dateRangeText(from start: Date, to end: Date?) -> String {
        let startText = start.appFormatted()
        if let end {
            let endText = end.appFormatted()
            return "\(startText) – \(endText)"
        }
        return "\(startText) – \(appLocalized("devam ediyor"))"
    }

    private func expenseSubtitle(_ base: String?, dueDate: Date?) -> String? {
        guard let dueDate else { return base }
        let dueText = appLocalized("Son ödeme: %@", dueDate.appFormatted())
        guard let base, !base.isEmpty else { return dueText }
        return "\(base) • \(dueText)"
    }
    
}

// Seçilen öğeyi saptamak için yardımcı model
struct SelectedEditItem: Identifiable {
    let id: UUID // veya projenizdeki ID tipi neyse (genelde UUID veya String olur)
    let category: ExpenseCategory
    let name: String
    let amount: Double
    var totalAmount: Double? = nil
    var installmentCount: Int? = nil
    var startMonth: Date? = nil
    var startDate: Date? = nil
    var endDate: Date? = nil
    var date: Date? = nil
    var interestRate: Double? = nil
    var dueDate: Date? = nil
}

struct ExpenseListItem: Identifiable {
    let id: UUID
    let title: String
    let subtitle: String?
    var subtitleAmount: Double? = nil
    let amount: Double
    let editItem: SelectedEditItem
}

private struct AllExpenseItemsView: View {
    let title: String
    let items: [ExpenseListItem]
    @Binding var paidExpenseIDs: Set<UUID>
    let onSelect: (ExpenseListItem) -> Void

    var body: some View {
        ZStack {
            Color.brandBackground.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        let isPaid = paidExpenseIDs.contains(item.id)
                        VStack(spacing: 7) {
                            Button {
                                onSelect(item)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .foregroundColor(.brandText.opacity(isPaid ? 0.5 : 0.85))
                                            .font(.subheadline)
                                            .strikethrough(isPaid, color: .brandText.opacity(0.45))
                                        if let subtitle = item.subtitle {
                                            if let subtitleAmount = item.subtitleAmount {
                                                HStack(spacing: 3) {
                                                    Text(subtitle)
                                                        .font(.caption2)
                                                        .foregroundColor(.brandText.opacity(0.4))
                                                    MoneyText(amount: subtitleAmount, fontSize: 11, weight: .semibold, color: .brandText.opacity(0.4))
                                                }
                                            } else {
                                                Text(subtitle)
                                                    .font(.caption2)
                                                    .foregroundColor(.brandText.opacity(0.4))
                                            }
                                        }
                                    }
                                    Spacer()
                                    MoneyText(
                                        amount: item.amount,
                                        fontSize: 15,
                                        weight: .semibold,
                                        color: .brandText
                                    )
                                }
                            }
                            .buttonStyle(.plain)

                            HStack {
                                Button {
                                    let paid = !isPaid
                                    ExpensePaymentStore.setPaid(paid, expenseID: item.id)
                                    paidExpenseIDs = ExpensePaymentStore.paidIDs()
                                } label: {
                                    Label("Bu ay ödendi", systemImage: isPaid ? "checkmark.circle.fill" : "circle")
                                        .font(.caption2.bold())
                                        .foregroundColor(isPaid ? .brandSecondary : Color.brandText.opacity(0.4))
                                }
                                .buttonStyle(.plain)

                                Spacer()
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .background(Color.brandCard)
                        .cornerRadius(8)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AddExpenseSheet: View {
    @ObservedObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    let category: ExpenseCategory
    
    // Eğer nil gelirse "Yeni Ekleme", dolu gelirse "Düzenleme" modunda çalışacak
    let editItem: SelectedEditItem?

    @State private var name = ""
    @State private var amount = ""
    @State private var totalAmount = ""
    @State private var monthlyAmount = ""
    @State private var interestRate = ""
    @State private var installmentCount = ""
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var paymentDate = Date()
    @State private var startMonth = Date()
    @State private var includeEndDate = false
    @State private var dueDate: Date?
    @State private var dueDateDraft = Date()
    @State private var showingDueDatePicker = false
    @State private var isInterestLoan = false
    @State private var isInterestInstallment = false
    @State private var showingAllPaymentInstallments = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.brandBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        formFields
                        saveButton
                        
                        // Eğer Düzenleme modundaysak aşağıya bir de "Sil" butonu ekliyoruz
                        if editItem != nil {
                            deleteButton
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(editItem == nil ? category.title : appLocalized("Düzenle: %@", category.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("İptal") { dismiss() }
                }
            }
            .onAppear {
                // Sayfa açıldığında eğer düzenleme modundaysak eski verileri doldur
                if let editItem {
                    name = editItem.name
                    let formattedAmount = decimalInputFormat(editItem.amount)
                    amount = formattedAmount
                    totalAmount = editItem.totalAmount.map(decimalInputFormat) ?? formattedAmount
                    monthlyAmount = formattedAmount
                    if let count = editItem.installmentCount {
                        installmentCount = "\(count)"
                    }
                    if let month = editItem.startMonth {
                        startMonth = month
                    }
                    if let date = editItem.startDate {
                        startDate = date
                    }
                    if let date = editItem.endDate {
                        endDate = date
                        includeEndDate = true
                    }
                    if let date = editItem.date {
                        paymentDate = date
                    }
                    if let interest = editItem.interestRate {
                        interestRate = decimalInputFormat(interest)
                        isInterestInstallment = editItem.category == .installment
                        isInterestLoan = editItem.category == .loan
                    }
                    if let date = editItem.dueDate {
                        dueDate = date
                        dueDateDraft = date
                    }
                }
            }
            .onChange(of: startDate) { _, _ in clampDueDateToBounds() }
            .onChange(of: endDate) { _, _ in clampDueDateToBounds() }
            .onChange(of: includeEndDate) { _, _ in clampDueDateToBounds() }
            .onChange(of: startMonth) { _, _ in clampDueDateToBounds() }
            .onChange(of: installmentCount) { _, _ in clampDueDateToBounds() }
        }
    }

    @ViewBuilder
    private var formFields: some View {
        styledTextField("Ad", text: $name)

        switch category {
        case .fixed:
            AmountTextField(placeholder: "Aylık tutar", text: $amount)
            AutoCloseDateField(title: "Başlangıç", date: $startDate)
            Toggle("Bitiş tarihi belirle", isOn: $includeEndDate)
                .foregroundColor(.brandText)
            if includeEndDate {
                AutoCloseDateField(title: "Bitiş", date: $endDate)
            }
        case .bill:
            AmountTextField(placeholder: "Fatura tutarı", text: $amount)
        case .installment:
            Picker("Taksit türü", selection: $isInterestInstallment) {
                Text("Normal").tag(false)
                Text("Faizli").tag(true)
            }
            .pickerStyle(.segmented)
            .tint(.orange)

            AmountTextField(placeholder: "Toplam tutar", text: $totalAmount)
            if isInterestInstallment {
                AmountTextField(placeholder: "Aylık faiz oranı (%)", text: $interestRate)
            }
            styledTextField("Taksit sayısı", text: $installmentCount, keyboard: .numberPad)
            AutoCloseDateField(title: "Başlangıç ayı", date: $startMonth)
            if isInterestInstallment, let monthlyPayment = calculatedInterestMonthlyPayment, let count = parseInt(installmentCount) {
                loanPaymentPlan(monthlyPayment: monthlyPayment, installmentCount: count)
            }
        case .loan:
            Picker("Kredi türü", selection: $isInterestLoan) {
                Text("Normal").tag(false)
                Text("Faizli").tag(true)
            }
            .pickerStyle(.segmented)
            .tint(.orange)

            AmountTextField(placeholder: "Toplam borç", text: $totalAmount)
            if isInterestLoan {
                AmountTextField(placeholder: "Aylık faiz oranı (%)", text: $interestRate)
            }
            styledTextField("Taksit sayısı", text: $installmentCount, keyboard: .numberPad)
            AutoCloseDateField(title: "Başlangıç ayı", date: $startMonth)
            if let monthlyPayment = calculatedLoanMonthlyPayment, let count = parseInt(installmentCount) {
                loanPaymentPlan(monthlyPayment: monthlyPayment, installmentCount: count)
            }
        case .oneTime:
            AmountTextField(placeholder: "Tutar", text: $amount)
            AutoCloseDateField(title: "Tarih", date: $paymentDate)
        case .exception:
            AmountTextField(placeholder: "Tutar", text: $amount)
            AutoCloseDateField(title: "Başlangıç", date: $startDate)
            AutoCloseDateField(title: "Bitiş", date: $endDate)
        }

        optionalDueDateField
    }

    private var saveButton: some View {
        Button(action: {
            Task {
                let success = await save()
                if success {
                    AppFeedback.success()
                    dismiss()
                }
            }
        }) {
            Text(LocalizedStringKey(editItem == nil ? "Kaydet" : "Değişiklikleri Kaydet"))
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.brandPrimary)
                .cornerRadius(14)
        }
        .disabled(!isFormValid)
    }
    
    private var deleteButton: some View {
        Button(action: {
            Task {
                if let editItem {
                    await deleteAction(id: editItem.id, cat: editItem.category)
                    dismiss()
                }
            }
        }) {
            Text("Veriyi Sil")
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.red.opacity(0.8))
                .cornerRadius(14)
        }
    }

    private var isFormValid: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch category {
        case .fixed, .bill:
            return AmountParser.isValidPositive(amount)
        case .installment:
            return AmountParser.isValidPositive(totalAmount)
                && (isInterestInstallment ? AmountParser.isValidPositive(interestRate) : true)
                && (editItem != nil ? true : parseInt(installmentCount) != nil)
        case .loan:
            return AmountParser.isValidPositive(totalAmount)
                && (isInterestLoan ? AmountParser.isValidPositive(interestRate) : true)
                && parseInt(installmentCount) != nil
        case .oneTime, .exception:
            return AmountParser.isValidPositive(amount)
        }
    }

    private func save() async -> Bool {
        switch category {
        case .fixed:
            guard let amountValue = AmountParser.parse(amount) else { return false }
            if let editItem {
                return await viewModel.updateFixedPayment(id: editItem.id, name: name, amount: amountValue, startDate: startDate, endDate: includeEndDate ? endDate : nil, dueDate: selectedDueDate)
            }
            return await viewModel.addFixedPayment(
                name: name,
                amount: amountValue,
                startDate: startDate,
                endDate: includeEndDate ? endDate : nil,
                dueDate: selectedDueDate
            )
        case .bill:
            guard let amountValue = AmountParser.parse(amount) else { return false }
            let billMonth = editItem?.startDate ?? Date()
            if let editItem {
                return await viewModel.updateBillPayment(id: editItem.id, name: name, amount: amountValue, startDate: startOfMonth(billMonth), endDate: endOfMonth(billMonth), dueDate: selectedDueDate)
            }
            return await viewModel.addBillPayment(
                name: name,
                amount: amountValue,
                startDate: startOfMonth(billMonth),
                endDate: endOfMonth(billMonth),
                dueDate: selectedDueDate
            )
        case .installment:
            guard let total = AmountParser.parse(totalAmount) else { return false }
            let count = parseInt(installmentCount) ?? 1
            let interest = isInterestInstallment ? AmountParser.parse(interestRate) : nil
            if let editItem {
                return await viewModel.updateInstallment(id: editItem.id, name: name, totalAmount: total, interestRate: interest, installmentCount: count, startMonth: startOfMonth(startMonth), dueDate: selectedDueDate)
            }
            return await viewModel.addInstallment(
                name: name,
                totalAmount: total,
                interestRate: interest,
                installmentCount: count,
                startMonth: startOfMonth(startMonth),
                dueDate: selectedDueDate
            )
        case .loan:
            guard let total = AmountParser.parse(totalAmount) else { return false }
            let count = parseInt(installmentCount) ?? 1
            guard let monthly = calculatedLoanMonthlyPayment else { return false }
            let interest: Double?
            if isInterestLoan {
                guard let parsedInterest = AmountParser.parse(interestRate) else { return false }
                interest = parsedInterest
            } else {
                interest = nil
            }
            if let editItem {
                return await viewModel.updateLoanPayment(id: editItem.id, name: name, totalDebt: total, monthlyAmount: monthly, interestRate: interest, installmentCount: count, startMonth: startOfMonth(startMonth), dueDate: selectedDueDate)
            }
            return await viewModel.addLoanPayment(
                name: name,
                totalDebt: total,
                monthlyAmount: monthly,
                interestRate: interest,
                installmentCount: count,
                startMonth: startOfMonth(startMonth),
                dueDate: selectedDueDate
            )
        case .oneTime:
            guard let amountValue = AmountParser.parse(amount) else { return false }
            if let editItem {
                return await viewModel.updateOneTimePayment(id: editItem.id, name: name, amount: amountValue, date: paymentDate, dueDate: selectedDueDate)
            }
            return await viewModel.addOneTimePayment(name: name, amount: amountValue, date: paymentDate, dueDate: selectedDueDate)
        case .exception:
            guard let amountValue = AmountParser.parse(amount) else { return false }
            if let editItem {
                return await viewModel.updateExceptionPayment(id: editItem.id, name: name, amount: amountValue, startDate: startDate, endDate: endDate, dueDate: selectedDueDate)
            }
            return await viewModel.addExceptionPayment(name: name, amount: amountValue, startDate: startDate, endDate: endDate, dueDate: selectedDueDate)
        }
    }

    private var selectedDueDate: Date? {
        dueDate
    }

    /// Son ödeme tarihinin seçilebileceği geçerli aralık. Kategoriye göre
    /// başlangıç/bitiş tarihi ya da başlangıç ayı + taksit sayısına göre hesaplanır.
    /// nil dönerse herhangi bir kısıtlama uygulanmaz.
    private var dueDateBounds: ClosedRange<Date>? {
        let calendar = Calendar.current

        switch category {
        case .fixed:
            let lower = calendar.startOfDay(for: startDate)
            guard includeEndDate else { return nil }
            let upper = calendar.startOfDay(for: endDate)
            guard upper >= lower else { return nil }
            return lower...upper

        case .exception:
            let lower = calendar.startOfDay(for: startDate)
            let upper = calendar.startOfDay(for: endDate)
            guard upper >= lower else { return nil }
            return lower...upper

        case .installment, .loan:
            guard let count = parseInt(installmentCount), count > 0,
                  let lower = calendar.date(from: calendar.dateComponents([.year, .month], from: startMonth)),
                  let lastMonthStart = calendar.date(byAdding: .month, value: count - 1, to: lower),
                  let daysInLastMonth = calendar.range(of: .day, in: .month, for: lastMonthStart),
                  let upper = calendar.date(byAdding: .day, value: daysInLastMonth.count - 1, to: lastMonthStart)
            else { return nil }
            return lower...upper

        case .bill, .oneTime:
            return nil
        }
    }

    private func clampDueDateToBounds() {
        guard let bounds = dueDateBounds, let current = dueDate else { return }
        if current < bounds.lowerBound {
            dueDate = bounds.lowerBound
            dueDateDraft = bounds.lowerBound
        } else if current > bounds.upperBound {
            dueDate = bounds.upperBound
            dueDateDraft = bounds.upperBound
        }
    }

    private var optionalDueDateField: some View {
        HStack(spacing: 10) {
            Text("Son ödeme tarihi")
                .foregroundColor(.brandText)

            Spacer()

            Button {
                if dueDate == nil {
                    dueDateDraft = dueDateBounds?.lowerBound ?? Date()
                }
                showingDueDatePicker = true
            } label: {
                Text(dueDate?.appFormatted(dateStyle: .short) ?? "--/--/----")
                    .font(dueDate == nil ? .caption2.monospaced() : .subheadline.monospacedDigit())
                    .foregroundColor(dueDate == nil ? Color.brandText.opacity(0.4) : .brandText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(width: 105, height: 34)
                    .background(Color.brandText.opacity(0.08))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingDueDatePicker) {
                Group {
                    if let bounds = dueDateBounds {
                        DatePicker(
                            "Son ödeme tarihi",
                            selection: $dueDateDraft,
                            in: bounds,
                            displayedComponents: .date
                        )
                    } else {
                        DatePicker(
                            "Son ödeme tarihi",
                            selection: $dueDateDraft,
                            displayedComponents: .date
                        )
                    }
                }
                .datePickerStyle(.graphical)
                .labelsHidden()
                .onChange(of: dueDateDraft) { _, newDate in
                    dueDate = newDate
                    // Gün takvimden seçilir seçilmez pencere otomatik kapanır.
                    showingDueDatePicker = false
                }
                .padding()
                .frame(minWidth: 320, minHeight: 380)
                .presentationCompactAdaptation(.popover)
            }

            if dueDate != nil {
                Button {
                    dueDate = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.brandText.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color.brandCard)
        .cornerRadius(12)
    }
    
    // Kategoriye göre silme tetiği
    private func deleteAction(id: UUID, cat: ExpenseCategory) async {
        switch cat {
        case .fixed: await viewModel.deleteFixedPayment(id: id)
        case .bill: await viewModel.deleteFixedPayment(id: id)
        case .installment: await viewModel.deleteInstallment(id: id)
        case .loan: await viewModel.deleteLoanPayment(id: id)
        case .oneTime: await viewModel.deleteOneTimePayment(id: id)
        case .exception: await viewModel.deleteExceptionPayment(id: id)
        }
    }

    private func styledTextField(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        TextField("", text: text, prompt: Text(LocalizedStringKey(placeholder)).foregroundColor(.brandText.opacity(0.55)))
            .keyboardType(keyboard)
            .padding(14)
            .background(Color.brandCard)
            .cornerRadius(12)
            .foregroundColor(.brandText)
    }

    private func parseInt(_ text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces))
    }

    private func startOfMonth(_ date: Date) -> Date {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? date
    }

    private func endOfMonth(_ date: Date) -> Date {
        let calendar = Calendar.current
        let monthStart = startOfMonth(date)
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart),
              let monthEnd = calendar.date(byAdding: .day, value: -1, to: nextMonth)
        else {
            return date
        }
        return monthEnd
    }

    private var calculatedInterestMonthlyPayment: Double? {
        guard let total = AmountParser.parse(totalAmount),
              let interest = AmountParser.parse(interestRate),
              let count = parseInt(installmentCount),
              total > 0,
              interest > 0,
              count > 0
        else {
            return nil
        }

        let monthlyRate = interest / 100
        let power = pow(1 + monthlyRate, Double(count))
        return total * monthlyRate * power / (power - 1)
    }

    private var calculatedLoanMonthlyPayment: Double? {
        guard let total = AmountParser.parse(totalAmount),
              let count = parseInt(installmentCount),
              total > 0,
              count > 0
        else {
            return nil
        }

        if isInterestLoan {
            guard let interest = AmountParser.parse(interestRate),
                  interest > 0
            else {
                return nil
            }

            let monthlyRate = interest / 100
            let power = pow(1 + monthlyRate, Double(count))
            return total * monthlyRate * power / (power - 1)
        }

        return total / Double(count)
    }

    private func loanPaymentPlan(monthlyPayment: Double, installmentCount: Int) -> some View {
        let totalPayment = monthlyPayment * Double(installmentCount)
        let visibleInstallmentCount = showingAllPaymentInstallments ? installmentCount : min(3, installmentCount)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Aylık ödeme")
                    .foregroundColor(.brandText.opacity(0.65))
                Spacer()
                MoneyText(amount: monthlyPayment, fontSize: 15, color: .orange)
            }

            VStack(spacing: 6) {
                ForEach(1...visibleInstallmentCount, id: \.self) { index in
                    let remaining = max(0, totalPayment - (monthlyPayment * Double(index)))
                    HStack {
                        Text("\(index). Ay")
                            .foregroundColor(.brandText.opacity(0.75))
                        Spacer()
                        MoneyText(amount: monthlyPayment, fontSize: 12, weight: .semibold, color: .brandText)
                        HStack(spacing: 2) {
                            Text("Kalan:")
                            MoneyText(amount: remaining, fontSize: 11, weight: .semibold, color: .brandText.opacity(0.45))
                        }
                        .foregroundColor(.brandText.opacity(0.45))
                    }
                    .font(.caption)
                }

                if installmentCount > 3 && !showingAllPaymentInstallments {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showingAllPaymentInstallments = true
                        }
                    } label: {
                        Text("Tümü")
                            .font(.caption.bold())
                            .foregroundColor(.brandPrimary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                } else if installmentCount > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showingAllPaymentInstallments = false
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.caption.bold())
                            .foregroundColor(.brandPrimary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
        }
        .padding(14)
        .background(Color.brandCard.opacity(0.75))
        .cornerRadius(12)
    }

    private func decimalInputFormat(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = currentAppLocale
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

// MARK: - Preview System
struct ExpenseView_Previews: PreviewProvider {
    static var previews: some View {
        ExpenseView()
    }
}
