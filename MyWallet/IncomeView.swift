import SwiftUI

struct IncomeView: View {
    @StateObject private var viewModel = IncomeViewModel()
    @State private var addingCategory: String?
    
    // Düzenlenmek üzere seçilen gelir öğesini tutacak state
    @State private var selectedIncome: IncomeResponse?

    private var categories: [(key: String, title: String, icon: String)] {
        [
            ("salary", appLocalized("Maaş"), "briefcase.fill"),
            ("extra_regular", appLocalized("Düzenli Ek Gelir"), "repeat.circle.fill"),
            ("receivable", appLocalized("Alacaklar"), "calendar.badge.clock"),
            ("other", appLocalized("Diğer Gelirler"), "ellipsis.circle.fill")
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                if viewModel.isLoading {
                    ProgressView().tint(.brandText)
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            ForEach(categories, id: \.key) { category in
                                categorySection(category: category)
                            }
                        }
                        .padding(20)
                    }
                }
            }
        }
        .task { await viewModel.loadIncomes() }
        // Ekleme Modu Sheet'i
        .sheet(item: Binding(
            get: { addingCategory.map { CategoryWrapper(key: $0) } },
            set: { addingCategory = $0?.key }
        )) { wrapper in
            AddIncomeSheet(
                viewModel: viewModel,
                category: wrapper.key,
                categoryTitle: categories.first { $0.key == wrapper.key }?.title ?? "",
                editIncome: nil
            )
        }
        // Düzenleme/Silme Modu Sheet'i
        .sheet(item: $selectedIncome) { income in
            AddIncomeSheet(
                viewModel: viewModel,
                category: income.category,
                categoryTitle: title(for: income.category),
                editIncome: income
            )
        }
    }

    private func categorySection(category: (key: String, title: String, icon: String)) -> some View {
        let items = viewModel.incomes(for: category.key)
        let displayedAmount = category.key == "salary" ? viewModel.currentSalaryAmount() : items.reduce(0) { $0 + $1.amount }
        let hasCurrentSalary = category.key == "salary" && viewModel.currentSalary() != nil

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: category.icon)
                        .foregroundColor(.brandSecondary)
                    Text(category.title)
                        .font(.headline)
                        .foregroundColor(.brandText)
                }
                Spacer()
                if displayedAmount > 0 {
                    // Ortak ₺ formatı kullanıldı
                    MoneyText(amount: displayedAmount, fontSize: 15, color: .brandSecondary)
                }
            }

            if !items.isEmpty {
                VStack(spacing: 8) {
                    ForEach(Array(items.prefix(2))) { income in
                        incomeRow(income: income) {
                            selectedIncome = income
                        }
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
                    AllIncomeItemsView(title: category.title, viewModel: viewModel, categoryKey: category.key, canSelect: true) { income in
                        selectedIncome = income
                    }
                } label: {
                    HStack {
                        Text("Daha Fazlası")
                        Spacer()
                        Image(systemName: "chevron.right.circle.fill")
                    }
                    .font(.footnote.bold())
                    .foregroundColor(.brandSecondary)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(Color.brandSecondary.opacity(0.10))
                    .cornerRadius(10)
                }
            }

            Button(action: { addingCategory = category.key }) {
                HStack {
                    Image(systemName: "plus")
                    Text(LocalizedStringKey(category.key == "salary" ? (hasCurrentSalary ? "Maaşı Güncelle" : "Maaş Ekle") : "Ekle"))
                }
                .font(.footnote.bold())
                .foregroundColor(.brandSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.brandSecondary.opacity(0.12))
                .cornerRadius(10)
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }

    private func incomeRow(income: IncomeResponse, onTap: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName(for: income)).foregroundColor(.brandText.opacity(0.85)).font(.subheadline)
                if isRecurringIncome(income), let startDate = income.startDate {
                    Text(dateRangeText(from: startDate, to: income.endDate))
                        .font(.caption2)
                        .foregroundColor(.brandText.opacity(0.4))
                } else if let date = income.expectedDate {
                    Text(date.appFormatted())
                        .font(.caption2)
                        .foregroundColor(.brandText.opacity(0.4))
                }
            }
            Spacer()
            // Ortak ₺ formatı kullanıldı
            MoneyText(amount: income.amount, fontSize: 15, weight: .semibold, color: .brandText)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Color.brandBackground.opacity(0.4))
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap() // Dokunma aksiyonu
        }
        .swipeActions {
            Button(role: .destructive) {
                Task { await viewModel.deleteIncome(id: income.id) }
            } label: {
                Label("Sil", systemImage: "trash")
            }
        }
    }

    private func title(for category: String) -> String {
        if category == "extra" { return appLocalized("Düzenli Ek Gelir") }
        if category == "extra_irregular" { return appLocalized("Diğer Gelirler") }
        return categories.first { $0.key == category }?.title ?? ""
    }

    private func isRecurringIncome(_ income: IncomeResponse) -> Bool {
        income.category == "salary" || income.category == "extra_regular" || income.category == "extra"
    }

    private func dateRangeText(from start: Date, to end: Date?) -> String {
        let startText = start.appFormatted()
        if let end {
            let endText = end.appFormatted()
            return "\(startText) - \(endText)"
        }
        return "\(startText) - \(appLocalized("devam ediyor"))"
    }
}

private struct AllIncomeItemsView: View {
    let title: String
    @ObservedObject var viewModel: IncomeViewModel
    let categoryKey: String
    let canSelect: Bool
    let onSelect: (IncomeResponse) -> Void

    private var items: [IncomeResponse] {
        viewModel.incomes(for: categoryKey)
    }

    var body: some View {
        ZStack {
            Color.brandBackground.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(items) { income in
                        Button {
                            onSelect(income)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(displayName(for: income))
                                        .foregroundColor(.brandText.opacity(0.85))
                                        .font(.subheadline)
                                    if let dateText = subtitle(for: income) {
                                        Text(dateText)
                                            .font(.caption2)
                                            .foregroundColor(.brandText.opacity(0.4))
                                    }
                                }
                                Spacer()
                                MoneyText(amount: income.amount, fontSize: 15, weight: .semibold, color: .brandText)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(Color.brandCard)
                            .cornerRadius(8)
                        }
                        .disabled(!canSelect)
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func subtitle(for income: IncomeResponse) -> String? {
        if (income.category == "salary" || income.category == "extra_regular" || income.category == "extra"),
           let startDate = income.startDate {
            let startText = startDate.appFormatted()
            if let endDate = income.endDate {
                return "\(startText) - \(endDate.appFormatted())"
            }
            return "\(startText) - \(appLocalized("devam ediyor"))"
        }
        return income.expectedDate?.appFormatted()
    }
}

private func displayName(for income: IncomeResponse) -> String {
    if income.category == "salary", income.endDate != nil {
        return appLocalized("Maaş (Eski)")
    }
    return income.name
}

private struct CategoryWrapper: Identifiable {
    var key: String
    var id: String { key }
}

private enum SalaryUpdateMode: String, CaseIterable, Identifiable {
    case now
    case customDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .now: return appLocalized("Şimdi güncelle")
        case .customDate: return appLocalized("Tarih seç")
        }
    }
}

struct AddIncomeSheet: View {
    @ObservedObject var viewModel: IncomeViewModel
    @Environment(\.dismiss) private var dismiss
    let category: String
    let categoryTitle: String
    
    // Düzenlenecek veri nesnesi (nil ise ekleme modudur)
    let editIncome: IncomeResponse?

    @State private var amount = ""
    @State private var note = ""
    @State private var expectedDate = Date()
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var includeDate = false
    @State private var includeEndDate = false
    @State private var salaryUpdateMode: SalaryUpdateMode = .now

    private var normalizedCategory: String {
        switch category {
        case "extra":
            return "extra_regular"
        case "extra_irregular":
            return "other"
        default:
            return category
        }
    }

    private var recurringIncomeCategory: Bool { normalizedCategory == "salary" || normalizedCategory == "extra_regular" }
    private var showsNoteField: Bool { normalizedCategory == "extra_regular" || normalizedCategory == "other" || normalizedCategory == "receivable" }
    private var showsDateField: Bool { normalizedCategory == "receivable" || normalizedCategory == "other" }
    private var isSalaryCategory: Bool { normalizedCategory == "salary" }
    private var hasCurrentSalary: Bool { viewModel.currentSalary() != nil }
    private var isSalaryUpdateFlow: Bool { isSalaryCategory && editIncome == nil && hasCurrentSalary }
    private var navigationTitle: String {
        if isSalaryCategory {
            if editIncome != nil { return appLocalized("Maaşı Düzenle") }
            return appLocalized(hasCurrentSalary ? "Maaşı Güncelle" : "Maaş Ekle")
        }
        return editIncome == nil ? categoryTitle : appLocalized("Düzenle: %@", categoryTitle)
    }

    private var requestName: String {
        if isSalaryCategory {
            return savedEndDate == nil ? "Güncel Maaş" : "Maaş"
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalizedCategory == "receivable" {
            return trimmedNote.isEmpty ? categoryTitle : trimmedNote
        }
        return trimmedNote.isEmpty ? categoryTitle : "\(categoryTitle) – \(trimmedNote)"
    }

    private var noteFieldPlaceholder: String {
        if normalizedCategory == "receivable" {
            return appLocalized("Alacak adı")
        }
        return appLocalized("Not (opsiyonel, örn: Freelance işi)")
    }

    private var savedStartDate: Date? {
        recurringIncomeCategory ? (isSalaryUpdateFlow ? effectiveStartDate : startDate) : nil
    }

    private var savedEndDate: Date? {
        guard recurringIncomeCategory else { return nil }
        if isSalaryUpdateFlow { return nil }
        return includeEndDate ? endDate : nil
    }

    private var saveButtonTitle: String {
        if isSalaryUpdateFlow { return appLocalized("Maaşı Güncelle") }
        if isSalaryCategory && editIncome == nil { return appLocalized("Ekle") }
        return editIncome == nil ? appLocalized("Kaydet") : appLocalized("Değişiklikleri Kaydet")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.brandBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        AmountTextField(
                            placeholder: normalizedCategory == "salary"
                                ? appLocalized(hasCurrentSalary ? "Yeni maaş tutarı" : "Maaş tutarı")
                                : appLocalized("Tutar"),
                            text: $amount
                        )

                        if showsNoteField {
                            TextField("", text: $note, prompt: Text(noteFieldPlaceholder).foregroundColor(.brandText.opacity(0.55)))
                                .padding(14)
                                .background(Color.brandCard)
                                .cornerRadius(12)
                                .foregroundColor(.brandText)
                        }

                        if showsDateField {
                            AutoCloseDateField(
                                title: appLocalized(normalizedCategory == "receivable" ? "Beklenen tarih" : "Gelir tarihi"),
                                date: $expectedDate
                            )
                        }

                        if isSalaryUpdateFlow {
                            Picker("Güncelleme zamanı", selection: $salaryUpdateMode) {
                                ForEach(SalaryUpdateMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .tint(.brandSecondary)

                            if salaryUpdateMode == .customDate {
                                AutoCloseDateField(title: "Başlangıç tarihi", date: $startDate)
                            }
                        } else if recurringIncomeCategory {
                            AutoCloseDateField(title: "Başlangıç tarihi", date: $startDate)
                            Toggle("Bitiş tarihi belirle", isOn: $includeEndDate)
                                .foregroundColor(.brandText)
                            if includeEndDate {
                                AutoCloseDateField(title: "Bitiş tarihi", date: $endDate)
                            }
                        }

                        saveButton
                        
                        // Düzenleme modundaysak silme butonunu gösteriyoruz
                        if editIncome != nil {
                            deleteButton
                        }

                        Spacer()
                    }
                    .padding(20)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("İptal") { dismiss() }
                }
            }
            .onAppear {
                // Düzenleme modunda alanları eski verilerle dolduruyoruz
                if let editIncome {
                    amount = decimalInputFormat(editIncome.amount)
                    
                    if let date = editIncome.expectedDate {
                        expectedDate = date
                        includeDate = true
                    }

                    if let date = editIncome.startDate {
                        startDate = date
                    }
                    if let date = editIncome.endDate {
                        endDate = date
                        includeEndDate = true
                    }
                    
                    // "Kategori – Not" şeklinde birleşik kaydedilen metinden notu geri ayıklıyoruz
                    if editIncome.name.contains(" – ") {
                        let components = editIncome.name.components(separatedBy: " – ")
                        if components.count > 1 {
                            note = components[1]
                        }
                    } else if editIncome.name != categoryTitle {
                        note = editIncome.name
                    }
                }
            }
        }
    }

    private var saveButton: some View {
        Button(action: {
            Task {
                if let amountValue = AmountParser.parse(amount) {
                    let success: Bool
                    if let editIncome {
                        success = await viewModel.updateIncome(
                            id: editIncome.id,
                            name: requestName,
                            amount: amountValue,
                            category: normalizedCategory,
                            expectedDate: showsDateField ? expectedDate : nil,
                            startDate: savedStartDate,
                            endDate: savedEndDate
                        )
                    } else {
                        success = await viewModel.addIncome(
                            name: requestName,
                            amount: amountValue,
                            category: normalizedCategory,
                            expectedDate: showsDateField ? expectedDate : nil,
                            startDate: savedStartDate,
                            endDate: savedEndDate
                        )
                    }
                    if success {
                        AppFeedback.success()
                        dismiss()
                    }
                }
            }
        }) {
            Text(saveButtonTitle)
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
                if let editIncome {
                    await viewModel.deleteIncome(id: editIncome.id)
                    dismiss()
                }
            }
        }) {
            Text(appLocalized(isSalaryCategory ? "Maaşı Sil" : "Geliri Sil"))
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.red.opacity(0.8))
                .cornerRadius(14)
        }
    }

    private var isFormValid: Bool {
        guard AmountParser.isValidPositive(amount) else { return false }
        if recurringIncomeCategory && !isSalaryUpdateFlow && includeEndDate && endDate < startDate {
            return false
        }
        return true
    }

    private var effectiveStartDate: Date {
        normalizedCategory == "salary" && salaryUpdateMode == .now ? Date() : startDate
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

#Preview {
    IncomeView()
}
