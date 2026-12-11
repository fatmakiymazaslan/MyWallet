import SwiftUI
import Contacts
import ContactsUI
import Combine
import UIKit

@MainActor
final class CustomerViewModel: ObservableObject {
    @Published var customers: [CustomerRecord] = []
    @Published var receivables: [ReceivableResponse] = []
    @Published var payables: [PayableResponse] = []
    @Published var collections: [CariSettlementResponse] = []
    @Published var payments: [CariSettlementResponse] = []
    @Published var errorMessage: String?

    func load() {
        do {
            customers = try WalletStore.shared.customers()
            receivables = try WalletStore.shared.receivables()
            payables = try WalletStore.shared.payables()
            collections = try WalletStore.shared.receivableCollections()
            payments = try WalletStore.shared.payablePayments()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func add(name: String, phoneNumber: String?) -> Bool {
        do {
            _ = try WalletStore.shared.addCustomer(name: name, phoneNumber: phoneNumber)
            load()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func delete(_ customer: CustomerRecord) {
        do {
            try WalletStore.shared.deleteCustomer(id: customer.id)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func update(_ customer: CustomerRecord, name: String, phoneNumber: String?) -> CustomerRecord? {
        do {
            let updated = try WalletStore.shared.updateCustomer(id: customer.id, name: name, phoneNumber: phoneNumber)
            load()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            return updated
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

private enum CustomerBalanceFilter: String, CaseIterable, Identifiable {
    case all
    case receivable
    case payable
    case settled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return appLocalized("Tümü")
        case .receivable: return appLocalized("Alacağı Var")
        case .payable: return appLocalized("Borcu Var")
        case .settled: return appLocalized("Bakiyesi Kapalı")
        }
    }
}

struct CustomersView: View {
    @StateObject private var viewModel = CustomerViewModel()
    @State private var showingAdd = false
    @State private var showingContacts = false
    @State private var searchText = ""
    @State private var selectedFilter: CustomerBalanceFilter = .all

    private var filteredCustomers: [CustomerRecord] {
        viewModel.customers.filter { customer in
            let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = search.isEmpty
                || customer.name.localizedCaseInsensitiveContains(search)
                || (customer.phoneNumber?.localizedCaseInsensitiveContains(search) ?? false)
            guard matchesSearch else { return false }

            let balance = balances(for: customer)
            switch selectedFilter {
            case .all:
                return true
            case .receivable:
                return balance.receivable > 0.005
            case .payable:
                return balance.payable > 0.005
            case .settled:
                return balance.receivable <= 0.005 && balance.payable <= 0.005
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                if viewModel.customers.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 12) {
                        searchAndFilters

                        if filteredCustomers.isEmpty {
                            noResultsState
                        } else {
                            List {
                                ForEach(filteredCustomers) { customer in
                                    NavigationLink {
                                        CustomerDetailView(
                                            customer: customer,
                                            onCustomerUpdated: { viewModel.load() }
                                        )
                                    } label: {
                                        customerRow(customer)
                                    }
                                    .listRowBackground(Color.brandCard.opacity(0.86))
                                    .swipeActions {
                                        Button(role: .destructive) { viewModel.delete(customer) } label: {
                                            Label("Sil", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                        }
                    }
                }
            }
            .navigationTitle("Kişiler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showingContacts = true } label: {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                    }
                    .accessibilityLabel("Rehberden Seç")
                    Button { showingAdd = true } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .accessibilityLabel("Kişi Ekle")
                }
            }
        }
        .task { viewModel.load() }
        .onReceive(NotificationCenter.default.publisher(for: .walletDataChanged)) { _ in
            viewModel.load()
        }
        .sheet(isPresented: $showingAdd) {
            CustomerEditorSheet { name, phone in
                viewModel.add(name: name, phoneNumber: phone)
            }
        }
        .sheet(isPresented: $showingContacts) {
            ContactPicker { name, phone in
                _ = viewModel.add(name: name, phoneNumber: phone)
                showingContacts = false
            }
            .ignoresSafeArea()
        }
        .alert(
            "İşlem tamamlanamadı",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("Tamam", role: .cancel) { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var searchAndFilters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.brandText.opacity(0.5))
                TextField("Kişi veya telefon ara", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Color.brandText)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CustomerBalanceFilter.allCases) { filter in
                        Button {
                            selectedFilter = filter
                        } label: {
                            Text(filter.title)
                                .font(.caption.bold())
                                .foregroundStyle(selectedFilter == filter ? Color.brandTextOnAccent : Color.brandText.opacity(0.72))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(selectedFilter == filter ? Color.brandSecondary : Color.brandCard.opacity(0.9))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var noResultsState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.system(size: 42))
                .foregroundStyle(Color.brandText.opacity(0.3))
            Text("Eşleşen kişi bulunamadı")
                .font(.headline)
                .foregroundStyle(Color.brandText)
            Text("Arama metnini veya seçili filtreyi değiştirebilirsin.")
                .font(.subheadline)
                .foregroundStyle(Color.brandText.opacity(0.55))
                .multilineTextAlignment(.center)
            Button("Filtreleri Temizle") {
                searchText = ""
                selectedFilter = .all
            }
            .font(.subheadline.bold())
            .foregroundStyle(Color.brandSecondary)
            Spacer()
        }
        .padding(24)
    }

    private func customerRow(_ customer: CustomerRecord) -> some View {
        let balance = balances(for: customer)
        return HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.brandSecondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(customer.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                if let phone = customer.phoneNumber, !phone.isEmpty {
                    Text(phone)
                        .font(.caption)
                        .foregroundStyle(Color.brandText.opacity(0.55))
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                if balance.receivable > 0.005 {
                    Text(appLocalized("Alacak %@", appMoneyFormatted(balance.receivable)))
                        .font(.caption2.bold())
                        .foregroundStyle(Color.brandSecondary)
                }
                if balance.payable > 0.005 {
                    Text(appLocalized("Borç %@", appMoneyFormatted(balance.payable)))
                        .font(.caption2.bold())
                        .foregroundStyle(Color(red: 0.94, green: 0.38, blue: 0.38))
                }
                if balance.receivable <= 0.005 && balance.payable <= 0.005 {
                    Text("Bakiye kapalı")
                        .font(.caption2)
                        .foregroundStyle(Color.brandText.opacity(0.45))
                }
            }
        }
    }

    private func balances(for customer: CustomerRecord) -> (receivable: Double, payable: Double) {
        let receivable = viewModel.receivables
            .filter { customerMatches(id: $0.customerID, name: $0.counterpartyName, customer: customer) }
            .reduce(0) { $0 + $1.remainingAmount }
        let payable = viewModel.payables
            .filter { customerMatches(id: $0.customerID, name: $0.counterpartyName, customer: customer) }
            .reduce(0) { $0 + $1.remainingAmount }
        return (receivable, payable)
    }

    private func namesMatch(_ lhs: String, _ rhs: String) -> Bool {
        lhs.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare(rhs.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    private func customerMatches(id: UUID?, name: String, customer: CustomerRecord) -> Bool {
        if let id { return id == customer.id }
        return namesMatch(name, customer.name)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.2.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.brandSecondary)
            Text("Henüz kayıtlı kişi yok")
                .font(.title3.bold())
                .foregroundStyle(Color.brandText)
            Text("Kişileri elle ekleyebilir veya cihaz rehberinden seçebilirsin. Bilgiler yalnızca bu cihazda saklanır.")
                .font(.subheadline)
                .foregroundStyle(Color.brandText.opacity(0.62))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            HStack(spacing: 12) {
                Button("Kişi Ekle") { showingAdd = true }
                    .buttonStyle(.borderedProminent)
                Button("Rehberden Seç") { showingContacts = true }
                    .buttonStyle(.bordered)
            }
            .tint(.brandSecondary)
        }
    }
}

private struct CustomerMovement: Identifiable {
    enum Kind: Equatable {
        case receivable
        case payable
        case collection
        case payment

        var title: String {
            switch self {
            case .receivable: return appLocalized("Alacak")
            case .payable: return appLocalized("Borç")
            case .collection: return appLocalized("Tahsilat")
            case .payment: return appLocalized("Ödeme")
            }
        }

        var icon: String {
            switch self {
            case .receivable: return "arrow.down.left.circle.fill"
            case .payable: return "arrow.up.right.circle.fill"
            case .collection: return "checkmark.circle.fill"
            case .payment: return "creditcard.circle.fill"
            }
        }

        var color: Color {
            switch self {
            case .receivable, .collection: return .brandSecondary
            case .payable, .payment: return Color(red: 0.94, green: 0.38, blue: 0.38)
            }
        }
    }

    let id: String
    let kind: Kind
    let amount: Double
    let date: Date
    let note: String?
    let paymentMethod: CariPaymentMethod?
    let remainingAmount: Double?
    let isSettled: Bool?
}

private struct CustomerDetailView: View {
    @State private var customer: CustomerRecord
    @State private var receivables: [ReceivableResponse] = []
    @State private var payables: [PayableResponse] = []
    @State private var collections: [CariSettlementResponse] = []
    @State private var payments: [CariSettlementResponse] = []
    @State private var showingEditor = false
    @State private var shareFile: CustomerShareFile?
    @State private var lastSharedURL: URL?
    @State private var errorMessage: String?
    let onCustomerUpdated: () -> Void

    private let debtColor = Color(red: 0.94, green: 0.38, blue: 0.38)

    init(customer: CustomerRecord, onCustomerUpdated: @escaping () -> Void) {
        _customer = State(initialValue: customer)
        self.onCustomerUpdated = onCustomerUpdated
    }

    private var customerReceivables: [ReceivableResponse] {
        receivables.filter { customerMatches(id: $0.customerID, name: $0.counterpartyName) }
    }

    private var customerPayables: [PayableResponse] {
        payables.filter { customerMatches(id: $0.customerID, name: $0.counterpartyName) }
    }

    private var customerCollections: [CariSettlementResponse] {
        collections.filter { customerMatches(id: $0.customerID, name: $0.counterpartyName) }
    }

    private var customerPayments: [CariSettlementResponse] {
        payments.filter { customerMatches(id: $0.customerID, name: $0.counterpartyName) }
    }

    private var totalReceivable: Double {
        customerReceivables.reduce(0) { $0 + $1.remainingAmount }
    }

    private var totalPayable: Double {
        customerPayables.reduce(0) { $0 + $1.remainingAmount }
    }

    private var netBalance: Double { totalReceivable - totalPayable }

    private var movements: [CustomerMovement] {
        let receivableMovements = customerReceivables.map { item in
            CustomerMovement(
                id: "receivable-\(item.id.uuidString)",
                kind: .receivable,
                amount: item.amount,
                date: item.date,
                note: item.note,
                paymentMethod: item.paymentMethod,
                remainingAmount: item.remainingAmount,
                isSettled: item.isSettled
            )
        }
        let payableMovements = customerPayables.map { item in
            CustomerMovement(
                id: "payable-\(item.id.uuidString)",
                kind: .payable,
                amount: item.amount,
                date: item.date,
                note: item.note,
                paymentMethod: item.paymentMethod,
                remainingAmount: item.remainingAmount,
                isSettled: item.isSettled
            )
        }
        let collectionMovements = customerCollections.map { item in
            CustomerMovement(
                id: "collection-\(item.id.uuidString)",
                kind: .collection,
                amount: item.amount,
                date: item.date,
                note: item.note,
                paymentMethod: item.paymentMethod,
                remainingAmount: nil,
                isSettled: nil
            )
        }
        let paymentMovements = customerPayments.map { item in
            CustomerMovement(
                id: "payment-\(item.id.uuidString)",
                kind: .payment,
                amount: item.amount,
                date: item.date,
                note: item.note,
                paymentMethod: item.paymentMethod,
                remainingAmount: nil,
                isSettled: nil
            )
        }
        return (receivableMovements + payableMovements + collectionMovements + paymentMovements)
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        ZStack {
            PremiumBackground()
            ScrollView {
                VStack(spacing: 16) {
                    identityCard
                    balanceCards
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    movementHistory
                }
                .padding(20)
            }
        }
        .navigationTitle(customer.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        prepareShareFile(format: .pdf)
                    } label: {
                        Label("PDF Paylaş", systemImage: "doc.richtext.fill")
                    }
                    Button {
                        prepareShareFile(format: .excel)
                    } label: {
                        Label("Excel Paylaş", systemImage: "tablecells.fill")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Kişi ekstresini paylaş")
            }
        }
        .task { loadData() }
        .sheet(isPresented: $showingEditor) {
            CustomerEditorSheet(customer: customer) { name, phone in
                updateCustomer(name: name, phone: phone)
            }
        }
        .sheet(item: $shareFile, onDismiss: removeSharedFile) { file in
            CustomerActivityView(items: [file.url])
                .ignoresSafeArea()
        }
    }

    private var identityCard: some View {
        Button {
            showingEditor = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Color.brandSecondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(customer.name)
                        .font(.title3.bold())
                        .foregroundStyle(Color.brandText)
                    if let phone = customer.phoneNumber, !phone.isEmpty {
                        Text(phone)
                            .font(.subheadline)
                            .foregroundStyle(Color.brandText.opacity(0.62))
                    } else {
                        Text("Telefon bilgisi yok")
                            .font(.caption)
                            .foregroundStyle(Color.brandText.opacity(0.42))
                    }
                }
                Spacer()
                Image(systemName: "pencil.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.brandSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(16)
        .background(Color.brandCard.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var balanceCards: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                balanceCard(title: "Toplam Alacak", amount: totalReceivable, icon: "arrow.down.left", color: .brandSecondary)
                balanceCard(title: "Toplam Borç", amount: totalPayable, icon: "arrow.up.right", color: debtColor)
            }

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Net Bakiye")
                        .font(.caption)
                        .foregroundStyle(Color.brandText.opacity(0.55))
                    MoneyText(
                        amount: abs(netBalance),
                        fontSize: 21,
                        weight: .bold,
                        color: netBalance > 0.005 ? .brandSecondary : (netBalance < -0.005 ? debtColor : .brandText)
                    )
                }
                Spacer()
                Text(appLocalized(netBalance > 0.005 ? "Alacağın var" : (netBalance < -0.005 ? "Borcun var" : "Hesap kapalı")))
                    .font(.caption.bold())
                    .foregroundStyle(netBalance > 0.005 ? Color.brandSecondary : (netBalance < -0.005 ? debtColor : Color.brandText.opacity(0.65)))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.brandText.opacity(0.06))
                    .clipShape(Capsule())
            }
            .padding(16)
            .background(Color.brandCard.opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func balanceCard(title: String, amount: Double, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon)
                .font(.caption.bold())
                .foregroundStyle(color)
            Text(LocalizedStringKey(title))
                .font(.caption2)
                .foregroundStyle(Color.brandText.opacity(0.55))
            MoneyText(amount: amount, fontSize: 16, weight: .bold, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.brandCard.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var movementHistory: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hesap Hareketleri")
                    .font(.headline)
                    .foregroundStyle(Color.brandText)
                Spacer()
                Text(appLocalized("%lld işlem", movements.count))
                    .font(.caption)
                    .foregroundStyle(Color.brandText.opacity(0.45))
            }

            if movements.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(Color.brandText.opacity(0.3))
                    Text("Bu kişiye ait henüz hesap hareketi yok.")
                        .font(.subheadline)
                        .foregroundStyle(Color.brandText.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ForEach(movements) { movement in
                    movementRow(movement)
                }
            }
        }
        .padding(16)
        .background(Color.brandCard.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func movementRow(_ movement: CustomerMovement) -> some View {
        HStack(spacing: 12) {
            Image(systemName: movement.kind.icon)
                .font(.title3)
                .foregroundStyle(movement.kind.color)
                .frame(width: 34, height: 34)
                .background(movement.kind.color.opacity(0.12))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(movement.kind.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.brandText)
                    if movement.isSettled == true {
                        Text(appLocalized(movement.kind == .receivable ? "Tahsil edildi" : "Ödendi"))
                            .font(.caption2.bold())
                            .foregroundStyle(movement.kind.color)
                    }
                }
                Text(movementSubtitle(movement))
                    .font(.caption2)
                    .foregroundStyle(Color.brandText.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                MoneyText(amount: movement.amount, fontSize: 14, weight: .semibold, color: movement.kind.color)
                if let remaining = movement.remainingAmount, remaining < movement.amount - 0.005, remaining > 0.005 {
                    Text(appLocalized("Kalan %@", appMoneyFormatted(remaining)))
                        .font(.caption2)
                        .foregroundStyle(Color.brandText.opacity(0.45))
                }
            }
        }
        .padding(.vertical, 7)
    }

    private func movementSubtitle(_ movement: CustomerMovement) -> String {
        var parts = [movement.date.appFormatted()]
        if let method = movement.paymentMethod { parts.append(method.title) }
        if let note = movement.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            parts.append(note)
        }
        return parts.joined(separator: " • ")
    }

    private func namesMatch(_ lhs: String, _ rhs: String) -> Bool {
        lhs.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare(rhs.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    private func customerMatches(id: UUID?, name: String) -> Bool {
        if let id { return id == customer.id }
        return namesMatch(name, customer.name)
    }

    private func loadData() {
        do {
            receivables = try WalletStore.shared.receivables()
            payables = try WalletStore.shared.payables()
            collections = try WalletStore.shared.receivableCollections()
            payments = try WalletStore.shared.payablePayments()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updateCustomer(name: String, phone: String?) -> Bool {
        do {
            customer = try WalletStore.shared.updateCustomer(id: customer.id, name: name, phoneNumber: phone)
            loadData()
            onCustomerUpdated()
            NotificationCenter.default.post(name: .walletDataChanged, object: nil)
            AppFeedback.success(appLocalized("Kişi bilgileri güncellendi."))
            return true
        } catch {
            errorMessage = error.localizedDescription
            AppFeedback.error()
            return false
        }
    }

    private enum ShareFormat {
        case pdf
        case excel
    }

    private func prepareShareFile(format: ShareFormat) {
        do {
            let document: WalletExportDocument
            let fileExtension: String
            switch format {
            case .pdf:
                document = try WalletDataTransfer.customerPDFDocument(customer: customer)
                fileExtension = "pdf"
            case .excel:
                document = try WalletDataTransfer.customerCSVDocument(customer: customer)
                fileExtension = "csv"
            }
            let safeName = customer.name
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: "-")
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("MyWallet-\(safeName.isEmpty ? "Kisi" : safeName)-Ekstre")
                .appendingPathExtension(fileExtension)
            try document.data.write(to: url, options: .atomic)
            lastSharedURL = url
            shareFile = CustomerShareFile(url: url)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            AppFeedback.error()
        }
    }

    private func removeSharedFile() {
        guard let url = lastSharedURL else { return }
        try? FileManager.default.removeItem(at: url)
        lastSharedURL = nil
        shareFile = nil
    }
}

private struct CustomerShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct CustomerActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct CustomerEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var phone: String
    @State private var saveFailed = false
    let isEditing: Bool
    let onSave: (String, String?) -> Bool

    init(customer: CustomerRecord? = nil, onSave: @escaping (String, String?) -> Bool) {
        _name = State(initialValue: customer?.name ?? "")
        _phone = State(initialValue: customer?.phoneNumber ?? "")
        isEditing = customer != nil
        self.onSave = onSave
    }

    private var trimmedPhone: String {
        phone.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isPhoneValid: Bool {
        guard !trimmedPhone.isEmpty else { return true }
        let allowed = CharacterSet(charactersIn: "+0123456789 ()-.")
        guard trimmedPhone.rangeOfCharacter(from: allowed.inverted) == nil else { return false }
        let plusCount = trimmedPhone.filter { $0 == "+" }.count
        guard plusCount == 0 || (plusCount == 1 && trimmedPhone.first == "+") else { return false }
        let digitCount = trimmedPhone.filter(\.isNumber).count
        return (10...15).contains(digitCount)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Ad / Firma adı", text: $name)
                Section {
                    TextField("Telefon (opsiyonel)", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                } footer: {
                    Text(LocalizedStringKey(isPhoneValid
                         ? "Örnek: +90 555 555 55 55"
                         : "Geçerli bir telefon numarası girin. Numara 10–15 rakam içermeli; + yalnızca başta kullanılabilir."))
                        .foregroundStyle(isPhoneValid ? Color.secondary : Color.red)
                }
                if saveFailed {
                    Text("Kişi kaydedilemedi. Aynı adla başka bir kayıt olup olmadığını kontrol edin.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .scrollContentBackground(.hidden)
            .background { PremiumBackground() }
            .navigationTitle(appLocalized(isEditing ? "Kişiyi Düzenle" : "Kişi Ekle"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("İptal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        if onSave(name, trimmedPhone.isEmpty ? nil : trimmedPhone) {
                            dismiss()
                        } else {
                            saveFailed = true
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !isPhoneValid)
                }
            }
        }
    }
}

struct ContactPicker: UIViewControllerRepresentable {
    let onSelect: (String, String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onSelect: (String, String?) -> Void
        init(onSelect: @escaping (String, String?) -> Void) { self.onSelect = onSelect }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? contact.organizationName
            let phone = contact.phoneNumbers.first?.value.stringValue
            onSelect(name, phone)
        }
    }
}

struct CustomerPickerField: View {
    @Binding var name: String
    let customers: [CustomerRecord]

    private var sortedCustomers: [CustomerRecord] {
        customers.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $name, prompt: Text("Kişi / Firma adı").foregroundColor(.brandText.opacity(0.55)))
                .foregroundStyle(Color.brandText)
            if !customers.isEmpty {
                Menu {
                    ForEach(sortedCustomers.prefix(5)) { customer in
                        Button(customer.name) { name = customer.name }
                    }
                    if sortedCustomers.count > 5 {
                        Divider()
                        Menu {
                            ForEach(sortedCustomers.dropFirst(5)) { customer in
                                Button(customer.name) { name = customer.name }
                            }
                        } label: {
                            Label("Daha Fazlası", systemImage: "ellipsis.circle")
                        }
                    }
                } label: {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.title3)
                        .foregroundStyle(Color.brandSecondary)
                }
                .accessibilityLabel("Kayıtlı Kişiler")
            }
        }
        .padding(14)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct CariPaymentMethodPicker: View {
    @Binding var selection: CariPaymentMethod

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Ödeme Yöntemi")
                .font(.caption.bold())
                .foregroundStyle(Color.brandText.opacity(0.62))
            Picker("Ödeme Yöntemi", selection: $selection) {
                ForEach(CariPaymentMethod.allCases) { method in
                    Label(method.title, systemImage: method.icon).tag(method)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

struct AddSettlementSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let actionTitle: String
    let customers: [String]
    let accent: Color
    let editItem: CariSettlementResponse?
    let onDelete: (() async -> Bool)?
    let onSave: (String, Double, Date, CariPaymentMethod, String?) async -> Bool

    @State private var selectedCustomer: String
    @State private var amount: String
    @State private var date: Date
    @State private var method: CariPaymentMethod
    @State private var note: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var showingDeleteConfirmation = false

    init(
        title: String,
        actionTitle: String,
        customers: [String],
        accent: Color,
        editItem: CariSettlementResponse? = nil,
        onDelete: (() async -> Bool)? = nil,
        onSave: @escaping (String, Double, Date, CariPaymentMethod, String?) async -> Bool
    ) {
        self.title = title
        self.actionTitle = actionTitle
        self.customers = customers
        self.accent = accent
        self.editItem = editItem
        self.onDelete = onDelete
        self.onSave = onSave
        _selectedCustomer = State(initialValue: editItem?.counterpartyName ?? "")
        _amount = State(initialValue: editItem.map {
            String(format: "%.2f", $0.amount).replacingOccurrences(of: ".", with: ",")
        } ?? "")
        _date = State(initialValue: editItem?.date ?? Date())
        _method = State(initialValue: editItem?.paymentMethod ?? .cash)
        _note = State(initialValue: editItem?.note ?? "")
    }

    private var availableCustomers: [String] {
        var values = customers
        if let current = editItem?.counterpartyName, !values.contains(where: { $0.localizedCaseInsensitiveCompare(current) == .orderedSame }) {
            values.insert(current, at: 0)
        }
        return values
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        Menu {
                            ForEach(availableCustomers, id: \.self) { customer in
                                Button(customer) { selectedCustomer = customer }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "person.crop.circle.fill")
                                Text(selectedCustomer.isEmpty ? appLocalized("Kişi / Firma Seç") : selectedCustomer)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                            }
                            .foregroundStyle(selectedCustomer.isEmpty ? Color.brandText.opacity(0.55) : .brandText)
                            .padding(14)
                            .background(Color.brandCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        AmountTextField(placeholder: "Tutar", text: $amount)
                        CariPaymentMethodPicker(selection: $method)

                        DatePicker("Tarih", selection: $date, displayedComponents: .date)
                            .foregroundStyle(Color.brandText)

                        TextField("", text: $note, prompt: Text("Not (opsiyonel)").foregroundStyle(Color.brandText.opacity(0.55)))
                            .foregroundStyle(Color.brandText)
                            .padding(14)
                            .background(Color.brandCard)
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task {
                                guard let value = AmountParser.parse(amount) else { return }
                                isSaving = true
                                let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
                                let success = await onSave(selectedCustomer, value, date, method, trimmedNote.isEmpty ? nil : trimmedNote)
                                isSaving = false
                                if success {
                                    AppFeedback.success()
                                    dismiss()
                                } else {
                                    errorMessage = appLocalized("Tutarı ve kalan bakiyeyi kontrol edip tekrar deneyin.")
                                    AppFeedback.error()
                                }
                            }
                        } label: {
                            Group {
                                if isSaving { ProgressView().tint(.brandText) }
                                else { Text(LocalizedStringKey(actionTitle)).bold() }
                            }
                            .foregroundStyle(Color.brandText)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(accent)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(selectedCustomer.isEmpty || !AmountParser.isValidPositive(amount) || isSaving)

                        if editItem != nil, onDelete != nil {
                            Button(role: .destructive) {
                                showingDeleteConfirmation = true
                            } label: {
                                Label(appLocalized(rollbackTitle), systemImage: "arrow.uturn.backward.circle.fill")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.red.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .disabled(isSaving)
                            .confirmationDialog(
                                "Bu işlem geri alınsın mı?",
                                isPresented: $showingDeleteConfirmation,
                                titleVisibility: .visible
                            ) {
                                Button(appLocalized(rollbackTitle), role: .destructive) {
                                    Task {
                                        isSaving = true
                                        let success = await onDelete?() ?? false
                                        isSaving = false
                                        if success {
                                            AppFeedback.success(appLocalized("İşlem geri alındı."))
                                            dismiss()
                                        } else {
                                            errorMessage = appLocalized("İşlem geri alınamadı. Lütfen tekrar deneyin.")
                                            AppFeedback.error()
                                        }
                                    }
                                }
                                Button("Vazgeç", role: .cancel) {}
                            } message: {
                                Text("Tutar ilgili bakiyeye geri eklenecek ve işlem geçmişinden kaldırılacak.")
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(appLocalized(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("İptal") { dismiss() } }
            }
        }
    }

    private var rollbackTitle: String {
        title.localizedCaseInsensitiveContains("tahsilat") ? "Tahsilatı Geri Al" : "Ödemeyi Geri Al"
    }
}
