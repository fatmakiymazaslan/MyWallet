import SwiftUI

struct PayablesView: View {
    @StateObject private var viewModel = PayableViewModel()
    @State private var showingAdd = false
    @State private var showingPayment = false
    @State private var selectedItem: PayableResponse?
    @State private var selectedPayment: CariSettlementResponse?
    @State private var searchText = ""
    @State private var statusFilter: CariRecordStatusFilter = .all
    @State private var paymentFilter: CariPaymentMethodFilter = .all
    private let debtColor = Color(red: 0.94, green: 0.38, blue: 0.38)

    private var filteredGroups: [(name: String, items: [PayableResponse], total: Double)] {
        let records = viewModel.payables.filter(matchesFilters)
        return Dictionary(grouping: records, by: \.counterpartyName)
            .map { name, items in
                (name: name, items: items, total: items.reduce(0) { $0 + $1.remainingAmount })
            }
            .sorted { $0.total != $1.total ? $0.total > $1.total : $0.name < $1.name }
    }

    private var filteredPayments: [CariSettlementResponse] {
        guard statusFilter == .all else { return [] }
        return viewModel.payments.filter { item in
            matchesSearch(name: item.counterpartyName, note: item.note, method: item.paymentMethod)
                && (paymentFilter.method == nil || item.paymentMethod == paymentFilter.method)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                if viewModel.isLoading {
                    ProgressView().tint(.brandText)
                } else if viewModel.payables.isEmpty && viewModel.payments.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            actionRow
                            searchAndFilters
                            if filteredGroups.isEmpty && filteredPayments.isEmpty {
                                noResultsState
                            } else {
                                ForEach(filteredGroups, id: \.name) { group in
                                    counterpartySection(group: group)
                                }
                                if !filteredPayments.isEmpty { paymentHistory }
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("Borçlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(debtColor)
                    }
                }
            }
        }
        .task { await viewModel.loadPayables() }
        .sheet(isPresented: $showingAdd, onDismiss: { Task { await viewModel.loadPayables() } }) {
            AddPayableSheet(viewModel: viewModel, editItem: nil)
        }
        .sheet(isPresented: $showingPayment, onDismiss: { Task { await viewModel.loadPayables() } }) {
            AddSettlementSheet(
                title: "Borç Ödemesi Ekle",
                actionTitle: "Ödemeyi Kaydet",
                customers: viewModel.groupedByCounterparty.filter { $0.total > 0.005 }.map(\.name),
                accent: debtColor
            ) { name, amount, date, method, note in
                await viewModel.addPayment(counterpartyName: name, amount: amount, date: date, paymentMethod: method, note: note)
            }
        }
        .sheet(item: $selectedItem, onDismiss: { Task { await viewModel.loadPayables() } }) { item in
            AddPayableSheet(viewModel: viewModel, editItem: item)
        }
        .sheet(item: $selectedPayment, onDismiss: { Task { await viewModel.loadPayables() } }) { item in
            AddSettlementSheet(
                title: "Ödemeyi Düzenle",
                actionTitle: "Değişiklikleri Kaydet",
                customers: viewModel.groupedByCounterparty.filter { $0.total > 0.005 }.map(\.name),
                accent: debtColor,
                editItem: item,
                onDelete: { await viewModel.deletePayment(id: item.id) }
            ) { name, amount, date, method, note in
                await viewModel.updatePayment(id: item.id, counterpartyName: name, customerID: nil, amount: amount, date: date, paymentMethod: method, note: note)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "building.2.crop.circle")
                .font(.system(size: 40))
                .foregroundColor(.brandText.opacity(0.25))
            Text("Henüz borç kaydı yok")
                .foregroundColor(.brandText.opacity(0.5))
            Button {
                showingAdd = true
            } label: {
                Text("İlk Borcu Ekle")
                    .font(.footnote.bold())
                    .foregroundColor(debtColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(debtColor.opacity(0.12))
                    .cornerRadius(10)
            }
            Button {
                showingPayment = true
            } label: {
                Text("Ödeme Ekle")
                    .font(.footnote.bold())
                    .foregroundColor(.brandText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(debtColor)
                    .cornerRadius(10)
            }
            .disabled(viewModel.payables.allSatisfy(\.isSettled))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var actionRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { actionButtons }
            VStack(spacing: 10) { actionButtons }
        }
        .font(.footnote.bold())
        .buttonStyle(.borderedProminent)
        .tint(debtColor)
    }

    @ViewBuilder private var actionButtons: some View {
            Button { showingAdd = true } label: {
                Label("Borç Ekle", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
            }
            Button { showingPayment = true } label: {
                Label("Ödeme Ekle", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
            }
            .disabled(viewModel.payables.allSatisfy(\.isSettled))
    }

    private var searchAndFilters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.brandText.opacity(0.5))
                TextField("Kişi veya not ara", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Color.brandText)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.brandText.opacity(0.45))
                    }
                    .accessibilityLabel("Aramayı Temizle")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Color.brandCard.opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CariRecordStatusFilter.allCases) { filter in
                            filterChip(filter)
                        }
                    }
                }

                Menu {
                    ForEach(CariPaymentMethodFilter.allCases) { filter in
                        Button {
                            paymentFilter = filter
                        } label: {
                            if paymentFilter == filter {
                                Label(filter.title, systemImage: "checkmark")
                            } else {
                                Text(filter.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: paymentFilter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        .font(.title3)
                        .foregroundStyle(paymentFilter == .all ? Color.brandText.opacity(0.7) : debtColor)
                        .frame(width: 38, height: 34)
                        .background(Color.brandCard.opacity(0.9))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Ödeme türünü filtrele")
                .accessibilityValue(Text(paymentFilter.title))
            }
        }
    }

    private func filterChip(_ filter: CariRecordStatusFilter) -> some View {
        Button { statusFilter = filter } label: {
            Text(filter.title)
                .font(.caption.bold())
                .foregroundStyle(statusFilter == filter ? Color.brandTextOnAccent : Color.brandText.opacity(0.72))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(statusFilter == filter ? debtColor : Color.brandCard.opacity(0.9))
                .clipShape(Capsule())
                .frame(minHeight: 44)
        }
        .accessibilityAddTraits(statusFilter == filter ? .isSelected : [])
    }

    private var noResultsState: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34))
                .foregroundStyle(Color.brandText.opacity(0.3))
            Text("Eşleşen borç bulunamadı")
                .font(.headline)
                .foregroundStyle(Color.brandText)
            Button("Filtreleri Temizle") {
                searchText = ""
                statusFilter = .all
                paymentFilter = .all
            }
            .font(.subheadline.bold())
            .foregroundStyle(debtColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var paymentHistory: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Son Ödemeler").font(.headline).foregroundStyle(Color.brandText)
            ForEach(filteredPayments) { item in
                HStack {
                    Image(systemName: item.paymentMethod.icon).foregroundStyle(debtColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.counterpartyName).font(.subheadline.bold()).foregroundStyle(Color.brandText)
                        Text("\(item.date.appFormatted()) • \(item.paymentMethod.title)")
                            .font(.caption2).foregroundStyle(Color.brandText.opacity(0.5))
                    }
                    Spacer()
                    MoneyText(amount: item.amount, fontSize: 14, weight: .semibold, color: debtColor)
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(Color.brandText.opacity(0.35))
                }
                .padding(10)
                .background(Color.brandText.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
                .onTapGesture { selectedPayment = item }
                .accessibilityHint("Ödemeyi düzenlemek veya geri almak için dokunun")
            }
        }
        .padding(16)
        .background(Color.brandCard.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func matchesFilters(_ item: PayableResponse) -> Bool {
        guard matchesSearch(name: item.counterpartyName, note: item.note, method: item.paymentMethod) else { return false }
        if let method = paymentFilter.method, item.paymentMethod != method { return false }

        switch statusFilter {
        case .all:
            return true
        case .open:
            return !item.isSettled && item.remainingAmount > 0.005
        case .overdue:
            guard !item.isSettled, item.remainingAmount > 0.005, let dueDate = item.dueDate else { return false }
            return Calendar.current.startOfDay(for: dueDate) < Calendar.current.startOfDay(for: Date())
        case .settled:
            return item.isSettled || item.remainingAmount <= 0.005
        }
    }

    private func matchesSearch(name: String, note: String?, method: CariPaymentMethod?) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return name.localizedCaseInsensitiveContains(query)
            || (note?.localizedCaseInsensitiveContains(query) ?? false)
            || (method?.title.localizedCaseInsensitiveContains(query) ?? false)
    }

    private func counterpartySection(group: (name: String, items: [PayableResponse], total: Double)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "building.2.crop.circle.fill")
                        .foregroundColor(debtColor)
                    Text(group.name)
                        .font(.headline)
                        .foregroundColor(.brandText)
                }
            }

            VStack(spacing: 8) {
                ForEach(group.items) { item in
                    payableRow(item: item) {
                        selectedItem = item
                    }
                }
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }

    private func payableRow(item: PayableResponse, onTap: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text((item.note?.isEmpty == false ? item.note! : item.date.appFormatted()))
                        .foregroundColor(.brandText.opacity(0.85))
                        .font(.subheadline)
                    if item.isSettled {
                        Text("Ödendi")
                            .font(.caption2.bold())
                            .foregroundColor(debtColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(debtColor.opacity(0.15))
                            .cornerRadius(6)
                    }
                }
                if let dueDate = item.dueDate {
                    Text("Vade: \(dueDate.appFormatted())")
                        .font(.caption2)
                        .foregroundColor(.brandText.opacity(0.4))
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                MoneyText(amount: item.remainingAmount, fontSize: 15, weight: .semibold, color: item.isSettled ? Color.brandText.opacity(0.4) : .brandText)
                if item.remainingAmount < item.amount && !item.isSettled {
                    Text("Toplam: \(appMoneyFormatted(item.amount))")
                        .font(.caption2).foregroundStyle(Color.brandText.opacity(0.4))
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Color.brandBackground.opacity(0.4))
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
        .swipeActions {
            Button(role: .destructive) {
                Task { await viewModel.deletePayable(id: item.id) }
            } label: {
                Label("Sil", systemImage: "trash")
            }
            Button {
                Task { await viewModel.toggleSettled(item) }
            } label: {
                Label(item.isSettled ? "Geri Al" : "Ödendi", systemImage: "checkmark.circle")
            }
            .tint(debtColor)
        }
    }
}

struct AddPayableSheet: View {
    @ObservedObject var viewModel: PayableViewModel
    let editItem: PayableResponse?
    @Environment(\.dismiss) private var dismiss

    @State private var counterpartyName = ""
    @State private var amount = ""
    @State private var date = Date()
    @State private var includeDueDate = false
    @State private var dueDate = Date()
    @State private var note = ""
    @State private var isSettled = false
    @State private var paymentMethod: CariPaymentMethod = .cash

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        CustomerPickerField(name: $counterpartyName, customers: viewModel.customers)

                        AmountTextField(placeholder: "Tutar", text: $amount)

                        CariPaymentMethodPicker(selection: $paymentMethod)

                        DatePicker("Tarih", selection: $date, displayedComponents: .date)
                            .foregroundColor(.brandText)

                        Toggle("Vade tarihi belirle", isOn: $includeDueDate)
                            .foregroundColor(.brandText)
                        if includeDueDate {
                            DatePicker("Vade tarihi", selection: $dueDate, displayedComponents: .date)
                                .foregroundColor(.brandText)
                        }

                        TextField("", text: $note, prompt: Text("Not (opsiyonel)").foregroundColor(.brandText.opacity(0.55)))
                            .padding(14)
                            .background(Color.brandCard)
                            .cornerRadius(12)
                            .foregroundColor(.brandText)

                        if editItem != nil {
                            Toggle("Ödendi", isOn: $isSettled)
                                .foregroundColor(.brandText)
                        }

                        saveButton

                        if editItem != nil {
                            deleteButton
                        }

                        Spacer()
                    }
                    .padding(20)
                }
            }
            .navigationTitle(editItem == nil ? "Borç Ekle" : "Borcu Düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("İptal") { dismiss() }
                }
            }
            .onAppear {
                if let editItem {
                    counterpartyName = editItem.counterpartyName
                    amount = decimalInputFormat(editItem.amount)
                    date = editItem.date
                    if let due = editItem.dueDate {
                        dueDate = due
                        includeDueDate = true
                    }
                    note = editItem.note ?? ""
                    isSettled = editItem.isSettled
                    paymentMethod = editItem.paymentMethod ?? .cash
                }
            }
        }
    }

    private var isFormValid: Bool {
        !counterpartyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && AmountParser.isValidPositive(amount)
    }

    private var saveButton: some View {
        Button {
            Task {
                guard let amountValue = AmountParser.parse(amount) else { return }
                let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
                let success: Bool
                if let editItem {
                    success = await viewModel.updatePayable(
                        id: editItem.id,
                        counterpartyName: counterpartyName,
                        amount: amountValue,
                        date: date,
                        dueDate: includeDueDate ? dueDate : nil,
                        note: trimmedNote.isEmpty ? nil : trimmedNote,
                        isSettled: isSettled,
                        paymentMethod: paymentMethod,
                        remainingAmount: isSettled
                            ? 0
                            : (editItem.isSettled ? amountValue : min(editItem.remainingAmount, amountValue))
                    )
                } else {
                    success = await viewModel.addPayable(
                        counterpartyName: counterpartyName,
                        amount: amountValue,
                        date: date,
                        dueDate: includeDueDate ? dueDate : nil,
                        note: trimmedNote.isEmpty ? nil : trimmedNote,
                        paymentMethod: paymentMethod
                    )
                }
                if success {
                    AppFeedback.success()
                    dismiss()
                }
            }
        } label: {
            Text(editItem == nil ? "Kaydet" : "Değişiklikleri Kaydet")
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
        Button {
            Task {
                if let editItem {
                    await viewModel.deletePayable(id: editItem.id)
                    dismiss()
                }
            }
        } label: {
            Text("Borcu Sil")
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.red.opacity(0.8))
                .cornerRadius(14)
        }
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
    PayablesView()
}
