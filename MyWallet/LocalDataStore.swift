import Foundation
import SwiftData

@Model
final class WalletRecord {
    @Attribute(.unique) var id: UUID
    var kind: String
    var payload: Data
    var createdAt: Date

    init(id: UUID = UUID(), kind: WalletRecordKind, payload: Data, createdAt: Date = Date()) {
        self.id = id
        self.kind = kind.rawValue
        self.payload = payload
        self.createdAt = createdAt
    }
}

enum WalletRecordKind: String, CaseIterable {
    case income
    case fixedPayment
    case installment
    case loanPayment
    case oneTimePayment
    case exceptionPayment
    case savingsGoal
    case receivable
    case payable
    case customer
    case receivableCollection
    case payablePayment
}

enum LocalDataError: LocalizedError {
    case invalidAmount
    case invalidDateRange
    case invalidInstallmentCount
    case recordNotFound
    case invalidCounterpartyName
    case amountExceedsOutstanding
    case duplicateCustomer
    case customerHasTransactions

    var errorDescription: String? {
        switch self {
        case .invalidAmount: return appLocalized("Tutar sıfırdan büyük olmalı.")
        case .invalidDateRange: return appLocalized("Bitiş tarihi başlangıç tarihinden önce olamaz.")
        case .invalidInstallmentCount: return appLocalized("Taksit sayısı sıfırdan büyük olmalı.")
        case .recordNotFound: return appLocalized("Kayıt bulunamadı.")
        case .invalidCounterpartyName: return appLocalized("Kişi veya firma adı boş olamaz.")
        case .amountExceedsOutstanding: return appLocalized("Tutar, seçilen kişinin kalan bakiyesinden büyük olamaz.")
        case .duplicateCustomer: return appLocalized("Bu adla kayıtlı başka bir kişi bulunuyor.")
        case .customerHasTransactions: return appLocalized("Hesap hareketi bulunan kişi silinemez. Önce ilgili alacak ve borç kayıtlarını temizleyin.")
        }
    }
}

@MainActor
final class WalletStore {
    static let shared = WalletStore()

    let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private init() {
        do {
            container = try ModelContainer(for: WalletRecord.self)
        } catch {
            fatalError("Yerel veritabanı oluşturulamadı: \(error)")
        }
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func incomes() throws -> [IncomeResponse] {
        try records(.income).map { record in
            let value = try decode(CreateIncomeRequest.self, from: record)
            return IncomeResponse(
                id: record.id,
                name: value.name,
                amount: value.amount,
                category: value.category,
                expectedDate: value.expectedDate,
                startDate: value.startDate,
                endDate: value.endDate,
                createdAt: record.createdAt
            )
        }
    }

    func addIncome(_ value: CreateIncomeRequest) throws -> IncomeResponse {
        try validateIncome(value)
        if value.category == "salary", let startDate = value.startDate {
            try closePreviousSalaries(before: startDate)
        }
        var stored = value
        if value.category == "salary" {
            stored.name = value.endDate == nil ? "Güncel Maaş" : "Maaş"
        }
        let record = try insert(.income, value: stored)
        return try incomeResponse(from: record)
    }

    func updateIncome(id: UUID, value: CreateIncomeRequest) throws -> IncomeResponse {
        try validateIncome(value)
        guard let record = try record(.income, id: id) else { throw LocalDataError.recordNotFound }
        var stored = value
        if value.category == "salary" {
            stored.name = value.endDate == nil ? "Güncel Maaş" : "Maaş"
        }
        record.payload = try encoder.encode(stored)
        try context.save()
        return try incomeResponse(from: record)
    }

    func fixedPayments() throws -> [FixedPaymentResponse] {
        try records(.fixedPayment).map { record in
            let value = try decode(CreateFixedPaymentRequest.self, from: record)
            return FixedPaymentResponse(id: record.id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
        }
    }

    func addFixedPayment(_ value: CreateFixedPaymentRequest) throws -> FixedPaymentResponse {
        try validateAmount(value.amount)
        if let endDate = value.endDate, endDate < value.startDate { throw LocalDataError.invalidDateRange }
        let record = try insert(.fixedPayment, value: value)
        return FixedPaymentResponse(id: record.id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
    }

    func updateFixedPayment(id: UUID, value: CreateFixedPaymentRequest) throws -> FixedPaymentResponse {
        try validateAmount(value.amount)
        if let endDate = value.endDate, endDate < value.startDate { throw LocalDataError.invalidDateRange }
        try update(.fixedPayment, id: id, value: value)
        return FixedPaymentResponse(id: id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
    }

    func installments(referenceDate: Date = Date()) throws -> [InstallmentResponse] {
        try records(.installment).map { record in
            let value = try decode(CreateInstallmentRequest.self, from: record)
            return installmentResponse(id: record.id, value: value, referenceDate: referenceDate)
        }
    }

    func addInstallment(_ value: CreateInstallmentRequest) throws -> InstallmentResponse {
        try validateAmount(value.totalAmount)
        guard value.installmentCount > 0 else { throw LocalDataError.invalidInstallmentCount }
        let record = try insert(.installment, value: value)
        return installmentResponse(id: record.id, value: value)
    }

    func updateInstallment(id: UUID, value: CreateInstallmentRequest) throws -> InstallmentResponse {
        try validateAmount(value.totalAmount)
        guard value.installmentCount > 0 else { throw LocalDataError.invalidInstallmentCount }
        try update(.installment, id: id, value: value)
        return installmentResponse(id: id, value: value)
    }

    func loanPayments(referenceDate: Date = Date()) throws -> [LoanPaymentResponse] {
        try records(.loanPayment).map { record in
            let value = try decode(CreateLoanPaymentRequest.self, from: record)
            return loanResponse(id: record.id, value: value, referenceDate: referenceDate)
        }
    }

    func addLoanPayment(_ value: CreateLoanPaymentRequest) throws -> LoanPaymentResponse {
        try validateAmount(value.totalDebt)
        guard value.installmentCount > 0 else { throw LocalDataError.invalidInstallmentCount }
        let record = try insert(.loanPayment, value: value)
        return loanResponse(id: record.id, value: value)
    }

    func updateLoanPayment(id: UUID, value: CreateLoanPaymentRequest) throws -> LoanPaymentResponse {
        try validateAmount(value.totalDebt)
        guard value.installmentCount > 0 else { throw LocalDataError.invalidInstallmentCount }
        try update(.loanPayment, id: id, value: value)
        return loanResponse(id: id, value: value)
    }

    func oneTimePayments() throws -> [OneTimePaymentResponse] {
        try records(.oneTimePayment).map { record in
            let value = try decode(CreateOneTimePaymentRequest.self, from: record)
            return OneTimePaymentResponse(id: record.id, name: value.name, amount: value.amount, date: value.date, dueDate: value.dueDate)
        }
    }

    func addOneTimePayment(_ value: CreateOneTimePaymentRequest) throws -> OneTimePaymentResponse {
        try validateAmount(value.amount)
        let record = try insert(.oneTimePayment, value: value)
        return OneTimePaymentResponse(id: record.id, name: value.name, amount: value.amount, date: value.date, dueDate: value.dueDate)
    }

    func updateOneTimePayment(id: UUID, value: CreateOneTimePaymentRequest) throws -> OneTimePaymentResponse {
        try validateAmount(value.amount)
        try update(.oneTimePayment, id: id, value: value)
        return OneTimePaymentResponse(id: id, name: value.name, amount: value.amount, date: value.date, dueDate: value.dueDate)
    }

    func exceptionPayments() throws -> [ExceptionPaymentResponse] {
        try records(.exceptionPayment).map { record in
            let value = try decode(CreateExceptionPaymentRequest.self, from: record)
            return ExceptionPaymentResponse(id: record.id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
        }
    }

    func addExceptionPayment(_ value: CreateExceptionPaymentRequest) throws -> ExceptionPaymentResponse {
        try validateAmount(value.amount)
        guard value.endDate >= value.startDate else { throw LocalDataError.invalidDateRange }
        let record = try insert(.exceptionPayment, value: value)
        return ExceptionPaymentResponse(id: record.id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
    }

    func updateExceptionPayment(id: UUID, value: CreateExceptionPaymentRequest) throws -> ExceptionPaymentResponse {
        try validateAmount(value.amount)
        guard value.endDate >= value.startDate else { throw LocalDataError.invalidDateRange }
        try update(.exceptionPayment, id: id, value: value)
        return ExceptionPaymentResponse(id: id, name: value.name, amount: value.amount, startDate: value.startDate, endDate: value.endDate, dueDate: value.dueDate)
    }

    func savingsGoals(referenceDate: Date = Date()) throws -> [SavingsGoalResponse] {
        let calendar = Calendar.current
        return try records(.savingsGoal).map { record in
            let value = try decode(CreateSavingsGoalRequest.self, from: record)
            let startMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: record.createdAt)) ?? record.createdAt
            let currentMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: referenceDate)) ?? referenceDate
            let monthDiff = calendar.dateComponents([.month], from: startMonth, to: currentMonth).month ?? 0
            let saved = Double(max(1, monthDiff + 1)) * value.monthlyTarget
            let progress = value.totalTarget.map { $0 > 0 ? min(1, saved / $0) : 1 } ?? 1
            return SavingsGoalResponse(id: record.id, name: value.name, monthlyTarget: value.monthlyTarget, totalTarget: value.totalTarget, progress: progress, createdAt: record.createdAt)
        }
    }

    func addSavingsGoal(_ value: CreateSavingsGoalRequest) throws -> SavingsGoalResponse {
        try validateAmount(value.monthlyTarget)
        let record = try insert(.savingsGoal, value: value)
        let progress = value.totalTarget.map { $0 > 0 ? min(1, value.monthlyTarget / $0) : 1 } ?? 1
        return SavingsGoalResponse(id: record.id, name: value.name, monthlyTarget: value.monthlyTarget, totalTarget: value.totalTarget, progress: progress, createdAt: record.createdAt)
    }

    func updateSavingsGoal(id: UUID, value: CreateSavingsGoalRequest) throws -> SavingsGoalResponse {
        try validateAmount(value.monthlyTarget)
        guard let record = try record(.savingsGoal, id: id) else { throw LocalDataError.recordNotFound }
        record.payload = try encoder.encode(value)
        try context.save()
        let progress = value.totalTarget.map { $0 > 0 ? min(1, value.monthlyTarget / $0) : 1 } ?? 1
        return SavingsGoalResponse(id: id, name: value.name, monthlyTarget: value.monthlyTarget, totalTarget: value.totalTarget, progress: progress, createdAt: record.createdAt)
    }

    func receivables() throws -> [ReceivableResponse] {
        try migrateCariCustomerIDsIfNeeded()
        return try records(.receivable).map { record in
            let value = try decode(CreateReceivableRequest.self, from: record)
            return receivableResponse(id: record.id, value: value, createdAt: record.createdAt)
        }
    }

    func addReceivable(_ value: CreateReceivableRequest) throws -> ReceivableResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        let record = try insert(.receivable, value: stored)
        return receivableResponse(id: record.id, value: stored, createdAt: record.createdAt)
    }

    func updateReceivable(id: UUID, value: CreateReceivableRequest) throws -> ReceivableResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        guard let record = try record(.receivable, id: id) else { throw LocalDataError.recordNotFound }
        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        record.payload = try encoder.encode(stored)
        try context.save()
        return receivableResponse(id: id, value: stored, createdAt: record.createdAt)
    }

    func payables() throws -> [PayableResponse] {
        try migrateCariCustomerIDsIfNeeded()
        return try records(.payable).map { record in
            let value = try decode(CreatePayableRequest.self, from: record)
            return payableResponse(id: record.id, value: value, createdAt: record.createdAt)
        }
    }

    func addPayable(_ value: CreatePayableRequest) throws -> PayableResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        let record = try insert(.payable, value: stored)
        return payableResponse(id: record.id, value: stored, createdAt: record.createdAt)
    }

    func updatePayable(id: UUID, value: CreatePayableRequest) throws -> PayableResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        guard let record = try record(.payable, id: id) else { throw LocalDataError.recordNotFound }
        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        record.payload = try encoder.encode(stored)
        try context.save()
        return payableResponse(id: id, value: stored, createdAt: record.createdAt)
    }

    func customers() throws -> [CustomerRecord] {
        try migrateCariCustomerIDsIfNeeded()
        return try decodedCustomers()
    }

    private func decodedCustomers() throws -> [CustomerRecord] {
        try records(.customer).map { record in
            var customer = try decode(CustomerRecord.self, from: record)
            customer.id = record.id
            return customer
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func addCustomer(name: String, phoneNumber: String?) throws -> CustomerRecord {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw LocalDataError.invalidCounterpartyName }
        if let existing = try decodedCustomers().first(where: { normalized($0.name) == normalized(trimmedName) }) {
            return existing
        }
        let customer = CustomerRecord(name: trimmedName, phoneNumber: phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines))
        let record = try insert(.customer, value: customer)
        var result = customer
        result.id = record.id
        return result
    }

    func updateCustomer(id: UUID, name: String, phoneNumber: String?) throws -> CustomerRecord {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw LocalDataError.invalidCounterpartyName }
        if try decodedCustomers().contains(where: { $0.id != id && normalized($0.name) == normalized(trimmedName) }) {
            throw LocalDataError.duplicateCustomer
        }
        guard let customerRecord = try record(.customer, id: id) else { throw LocalDataError.recordNotFound }
        let oldCustomer = try decode(CustomerRecord.self, from: customerRecord)
        var updatedCustomer = oldCustomer
        updatedCustomer.id = id
        updatedCustomer.name = trimmedName
        let trimmedPhone = phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        updatedCustomer.phoneNumber = trimmedPhone.isEmpty ? nil : trimmedPhone
        customerRecord.payload = try encoder.encode(updatedCustomer)

        for record in try records(.receivable) {
            var value = try decode(CreateReceivableRequest.self, from: record)
            guard value.customerID == id || (value.customerID == nil && normalized(value.counterpartyName) == normalized(oldCustomer.name)) else { continue }
            value.counterpartyName = trimmedName
            value.customerID = id
            record.payload = try encoder.encode(value)
        }
        for record in try records(.payable) {
            var value = try decode(CreatePayableRequest.self, from: record)
            guard value.customerID == id || (value.customerID == nil && normalized(value.counterpartyName) == normalized(oldCustomer.name)) else { continue }
            value.counterpartyName = trimmedName
            value.customerID = id
            record.payload = try encoder.encode(value)
        }
        for kind in [WalletRecordKind.receivableCollection, .payablePayment] {
            for record in try records(kind) {
                var value = try decode(CariSettlementRequest.self, from: record)
                guard value.customerID == id || (value.customerID == nil && normalized(value.counterpartyName) == normalized(oldCustomer.name)) else { continue }
                value.counterpartyName = trimmedName
                value.customerID = id
                record.payload = try encoder.encode(value)
            }
        }

        try context.save()
        return updatedCustomer
    }

    func deleteCustomer(id: UUID) throws {
        try migrateCariCustomerIDsIfNeeded()
        let hasReceivable = try records(.receivable).contains {
            try decode(CreateReceivableRequest.self, from: $0).customerID == id
        }
        let hasPayable = try records(.payable).contains {
            try decode(CreatePayableRequest.self, from: $0).customerID == id
        }
        let hasSettlement = try [WalletRecordKind.receivableCollection, .payablePayment].contains { kind in
            try records(kind).contains { try decode(CariSettlementRequest.self, from: $0).customerID == id }
        }
        guard !hasReceivable, !hasPayable, !hasSettlement else { throw LocalDataError.customerHasTransactions }
        try delete(.customer, id: id)
    }

    func receivableCollections() throws -> [CariSettlementResponse] {
        try migrateCariCustomerIDsIfNeeded()
        return try settlements(.receivableCollection)
    }

    func payablePayments() throws -> [CariSettlementResponse] {
        try migrateCariCustomerIDsIfNeeded()
        return try settlements(.payablePayment)
    }

    func addReceivableCollection(_ value: CariSettlementRequest) throws -> CariSettlementResponse {
        try applySettlement(value, sourceKind: .receivable, settlementKind: .receivableCollection)
    }

    func addPayablePayment(_ value: CariSettlementRequest) throws -> CariSettlementResponse {
        try applySettlement(value, sourceKind: .payable, settlementKind: .payablePayment)
    }

    func updateReceivableCollection(id: UUID, value: CariSettlementRequest) throws -> CariSettlementResponse {
        try updateSettlement(id: id, value: value, sourceKind: .receivable, settlementKind: .receivableCollection)
    }

    func updatePayablePayment(id: UUID, value: CariSettlementRequest) throws -> CariSettlementResponse {
        try updateSettlement(id: id, value: value, sourceKind: .payable, settlementKind: .payablePayment)
    }

    func deleteReceivableCollection(id: UUID) throws {
        try deleteSettlement(id: id, sourceKind: .receivable, settlementKind: .receivableCollection)
    }

    func deletePayablePayment(id: UUID) throws {
        try deleteSettlement(id: id, sourceKind: .payable, settlementKind: .payablePayment)
    }

    func delete(_ kind: WalletRecordKind, id: UUID) throws {
        guard let record = try record(kind, id: id) else { throw LocalDataError.recordNotFound }
        context.delete(record)
        try context.save()
    }

    func deleteAll() throws {
        for record in try context.fetch(FetchDescriptor<WalletRecord>()) {
            context.delete(record)
        }
        try context.save()
    }

    func backupRecords() throws -> [WalletBackupRecord] {
        try context.fetch(FetchDescriptor<WalletRecord>()).map {
            WalletBackupRecord(id: $0.id, kind: $0.kind, payload: $0.payload, createdAt: $0.createdAt)
        }
    }

    func restore(records backupRecords: [WalletBackupRecord]) throws {
        guard Set(backupRecords.map(\.id)).count == backupRecords.count else { throw LocalDataError.recordNotFound }
        for backup in backupRecords {
            guard let kind = WalletRecordKind(rawValue: backup.kind) else { throw LocalDataError.recordNotFound }
            try validatePayload(backup.payload, kind: kind)
        }

        for record in try context.fetch(FetchDescriptor<WalletRecord>()) {
            context.delete(record)
        }
        for backup in backupRecords {
            guard let kind = WalletRecordKind(rawValue: backup.kind) else { continue }
            context.insert(WalletRecord(id: backup.id, kind: kind, payload: backup.payload, createdAt: backup.createdAt))
        }
        try context.save()
    }

    private func records(_ kind: WalletRecordKind) throws -> [WalletRecord] {
        try context.fetch(FetchDescriptor<WalletRecord>())
            .filter { $0.kind == kind.rawValue }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private func record(_ kind: WalletRecordKind, id: UUID) throws -> WalletRecord? {
        try records(kind).first { $0.id == id }
    }

    private func insert<T: Encodable>(_ kind: WalletRecordKind, value: T) throws -> WalletRecord {
        let record = WalletRecord(kind: kind, payload: try encoder.encode(value))
        context.insert(record)
        try context.save()
        return record
    }

    private func update<T: Encodable>(_ kind: WalletRecordKind, id: UUID, value: T) throws {
        guard let record = try record(kind, id: id) else { throw LocalDataError.recordNotFound }
        record.payload = try encoder.encode(value)
        try context.save()
    }

    private func decode<T: Decodable>(_ type: T.Type, from record: WalletRecord) throws -> T {
        try decoder.decode(type, from: record.payload)
    }

    private func validatePayload(_ payload: Data, kind: WalletRecordKind) throws {
        switch kind {
        case .income: _ = try decoder.decode(CreateIncomeRequest.self, from: payload)
        case .fixedPayment: _ = try decoder.decode(CreateFixedPaymentRequest.self, from: payload)
        case .installment: _ = try decoder.decode(CreateInstallmentRequest.self, from: payload)
        case .loanPayment: _ = try decoder.decode(CreateLoanPaymentRequest.self, from: payload)
        case .oneTimePayment: _ = try decoder.decode(CreateOneTimePaymentRequest.self, from: payload)
        case .exceptionPayment: _ = try decoder.decode(CreateExceptionPaymentRequest.self, from: payload)
        case .savingsGoal: _ = try decoder.decode(CreateSavingsGoalRequest.self, from: payload)
        case .receivable: _ = try decoder.decode(CreateReceivableRequest.self, from: payload)
        case .payable: _ = try decoder.decode(CreatePayableRequest.self, from: payload)
        case .customer: _ = try decoder.decode(CustomerRecord.self, from: payload)
        case .receivableCollection, .payablePayment: _ = try decoder.decode(CariSettlementRequest.self, from: payload)
        }
    }

    private func receivableResponse(id: UUID, value: CreateReceivableRequest, createdAt: Date) -> ReceivableResponse {
        let remaining = value.isSettled ? 0 : max(0, value.remainingAmount ?? value.amount)
        return ReceivableResponse(id: id, counterpartyName: value.counterpartyName, customerID: value.customerID, amount: value.amount, date: value.date, dueDate: value.dueDate, note: value.note, isSettled: remaining <= 0.005, createdAt: createdAt, paymentMethod: value.paymentMethod, remainingAmount: remaining)
    }

    private func payableResponse(id: UUID, value: CreatePayableRequest, createdAt: Date) -> PayableResponse {
        let remaining = value.isSettled ? 0 : max(0, value.remainingAmount ?? value.amount)
        return PayableResponse(id: id, counterpartyName: value.counterpartyName, customerID: value.customerID, amount: value.amount, date: value.date, dueDate: value.dueDate, note: value.note, isSettled: remaining <= 0.005, createdAt: createdAt, paymentMethod: value.paymentMethod, remainingAmount: remaining)
    }

    private func settlements(_ kind: WalletRecordKind) throws -> [CariSettlementResponse] {
        try records(kind).map { record in
            let value = try decode(CariSettlementRequest.self, from: record)
            return CariSettlementResponse(id: record.id, counterpartyName: value.counterpartyName, customerID: value.customerID, amount: value.amount, date: value.date, paymentMethod: value.paymentMethod, note: value.note, createdAt: record.createdAt)
        }
        .sorted { $0.date > $1.date }
    }

    private func applySettlement(_ value: CariSettlementRequest, sourceKind: WalletRecordKind, settlementKind: WalletRecordKind) throws -> CariSettlementResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        stored.allocations = try applySettlementAmount(stored, sourceKind: sourceKind)

        let record = WalletRecord(kind: settlementKind, payload: try encoder.encode(stored))
        context.insert(record)
        try context.save()
        return CariSettlementResponse(id: record.id, counterpartyName: stored.counterpartyName, customerID: stored.customerID, amount: stored.amount, date: stored.date, paymentMethod: stored.paymentMethod, note: stored.note, createdAt: record.createdAt)
    }

    private func updateSettlement(id: UUID, value: CariSettlementRequest, sourceKind: WalletRecordKind, settlementKind: WalletRecordKind) throws -> CariSettlementResponse {
        try validateCounterparty(value.counterpartyName, amount: value.amount)
        try migrateCariCustomerIDsIfNeeded()
        guard let settlementRecord = try record(settlementKind, id: id) else { throw LocalDataError.recordNotFound }
        let oldValue = try decode(CariSettlementRequest.self, from: settlementRecord)

        var stored = value
        let customer = try resolveCustomer(id: value.customerID, name: value.counterpartyName)
        stored.customerID = customer.id
        stored.counterpartyName = customer.name
        let sameCustomer = customerMatches(id: oldValue.customerID, name: oldValue.counterpartyName, targetID: stored.customerID, targetName: stored.counterpartyName)
        let available = try outstandingAmount(for: stored, sourceKind: sourceKind) + (sameCustomer ? oldValue.amount : 0)
        guard stored.amount <= available + 0.005 else { throw LocalDataError.amountExceedsOutstanding }

        try reverseSettlement(oldValue, sourceKind: sourceKind)
        stored.allocations = try applySettlementAmount(stored, sourceKind: sourceKind)
        settlementRecord.payload = try encoder.encode(stored)
        try context.save()
        return CariSettlementResponse(id: id, counterpartyName: stored.counterpartyName, customerID: stored.customerID, amount: stored.amount, date: stored.date, paymentMethod: stored.paymentMethod, note: stored.note, createdAt: settlementRecord.createdAt)
    }

    private func deleteSettlement(id: UUID, sourceKind: WalletRecordKind, settlementKind: WalletRecordKind) throws {
        try migrateCariCustomerIDsIfNeeded()
        guard let settlementRecord = try record(settlementKind, id: id) else { throw LocalDataError.recordNotFound }
        let value = try decode(CariSettlementRequest.self, from: settlementRecord)
        try reverseSettlement(value, sourceKind: sourceKind)
        context.delete(settlementRecord)
        try context.save()
    }

    private func applySettlementAmount(_ value: CariSettlementRequest, sourceKind: WalletRecordKind) throws -> [CariSettlementAllocation] {
        var remainingPayment = value.amount
        let matching = try matchingSourceRecords(for: value, sourceKind: sourceKind, onlyOpen: true)
        let outstanding = try outstandingAmount(in: matching, sourceKind: sourceKind)
        guard value.amount <= outstanding + 0.005 else { throw LocalDataError.amountExceedsOutstanding }
        var allocations = [CariSettlementAllocation]()

        for record in matching where remainingPayment > 0.005 {
            if sourceKind == .receivable {
                var item = try decode(CreateReceivableRequest.self, from: record)
                let current = item.remainingAmount ?? item.amount
                let applied = min(current, remainingPayment)
                item.remainingAmount = max(0, current - applied)
                item.isSettled = (item.remainingAmount ?? 0) <= 0.005
                record.payload = try encoder.encode(item)
                allocations.append(CariSettlementAllocation(sourceID: record.id, amount: applied))
                remainingPayment -= applied
            } else {
                var item = try decode(CreatePayableRequest.self, from: record)
                let current = item.remainingAmount ?? item.amount
                let applied = min(current, remainingPayment)
                item.remainingAmount = max(0, current - applied)
                item.isSettled = (item.remainingAmount ?? 0) <= 0.005
                record.payload = try encoder.encode(item)
                allocations.append(CariSettlementAllocation(sourceID: record.id, amount: applied))
                remainingPayment -= applied
            }
        }
        return allocations
    }

    private func reverseSettlement(_ value: CariSettlementRequest, sourceKind: WalletRecordKind) throws {
        if let allocations = value.allocations, !allocations.isEmpty {
            for allocation in allocations.reversed() {
                guard let sourceRecord = try record(sourceKind, id: allocation.sourceID) else { continue }
                try restore(amount: allocation.amount, to: sourceRecord, sourceKind: sourceKind)
            }
            return
        }

        var remainingToRestore = value.amount
        let matching = try matchingSourceRecords(for: value, sourceKind: sourceKind, onlyOpen: false)
        for sourceRecord in matching.reversed() where remainingToRestore > 0.005 {
            let restored = try restore(amount: remainingToRestore, to: sourceRecord, sourceKind: sourceKind)
            remainingToRestore -= restored
        }
    }

    @discardableResult
    private func restore(amount: Double, to record: WalletRecord, sourceKind: WalletRecordKind) throws -> Double {
        if sourceKind == .receivable {
            var item = try decode(CreateReceivableRequest.self, from: record)
            let current = item.remainingAmount ?? (item.isSettled ? 0 : item.amount)
            let restored = min(amount, max(0, item.amount - current))
            item.remainingAmount = current + restored
            item.isSettled = (item.remainingAmount ?? 0) <= 0.005
            record.payload = try encoder.encode(item)
            return restored
        }
        var item = try decode(CreatePayableRequest.self, from: record)
        let current = item.remainingAmount ?? (item.isSettled ? 0 : item.amount)
        let restored = min(amount, max(0, item.amount - current))
        item.remainingAmount = current + restored
        item.isSettled = (item.remainingAmount ?? 0) <= 0.005
        record.payload = try encoder.encode(item)
        return restored
    }

    private func matchingSourceRecords(for value: CariSettlementRequest, sourceKind: WalletRecordKind, onlyOpen: Bool) throws -> [WalletRecord] {
        try records(sourceKind).filter { record in
            if sourceKind == .receivable {
                let item = try? decode(CreateReceivableRequest.self, from: record)
                return item.map {
                    customerMatches(id: $0.customerID, name: $0.counterpartyName, targetID: value.customerID, targetName: value.counterpartyName)
                        && (!onlyOpen || (!$0.isSettled && ($0.remainingAmount ?? $0.amount) > 0.005))
                } ?? false
            }
            let item = try? decode(CreatePayableRequest.self, from: record)
            return item.map {
                customerMatches(id: $0.customerID, name: $0.counterpartyName, targetID: value.customerID, targetName: value.counterpartyName)
                    && (!onlyOpen || (!$0.isSettled && ($0.remainingAmount ?? $0.amount) > 0.005))
            } ?? false
        }
    }

    private func outstandingAmount(for value: CariSettlementRequest, sourceKind: WalletRecordKind) throws -> Double {
        try outstandingAmount(in: matchingSourceRecords(for: value, sourceKind: sourceKind, onlyOpen: true), sourceKind: sourceKind)
    }

    private func outstandingAmount(in records: [WalletRecord], sourceKind: WalletRecordKind) throws -> Double {
        try records.reduce(0) { partial, record in
            if sourceKind == .receivable {
                let item = try decode(CreateReceivableRequest.self, from: record)
                return partial + (item.remainingAmount ?? item.amount)
            }
            let item = try decode(CreatePayableRequest.self, from: record)
            return partial + (item.remainingAmount ?? item.amount)
        }
    }

    private func migrateCariCustomerIDsIfNeeded() throws {
        let kinds: [WalletRecordKind] = [.receivable, .payable, .receivableCollection, .payablePayment]
        var namesNeedingCustomer = Set<String>()

        for kind in kinds {
            for record in try records(kind) {
                switch kind {
                case .receivable:
                    let value = try decode(CreateReceivableRequest.self, from: record)
                    if value.customerID == nil { namesNeedingCustomer.insert(value.counterpartyName) }
                case .payable:
                    let value = try decode(CreatePayableRequest.self, from: record)
                    if value.customerID == nil { namesNeedingCustomer.insert(value.counterpartyName) }
                case .receivableCollection, .payablePayment:
                    let value = try decode(CariSettlementRequest.self, from: record)
                    if value.customerID == nil { namesNeedingCustomer.insert(value.counterpartyName) }
                default:
                    break
                }
            }
        }
        guard !namesNeedingCustomer.isEmpty else { return }

        var customerByName = [String: CustomerRecord]()
        for customer in try decodedCustomers() {
            customerByName[normalized(customer.name)] = customer
        }
        for name in namesNeedingCustomer where customerByName[normalized(name)] == nil {
            let customer = try addCustomer(name: name, phoneNumber: nil)
            customerByName[normalized(name)] = customer
        }

        var changed = false
        for kind in kinds {
            for record in try records(kind) {
                switch kind {
                case .receivable:
                    var value = try decode(CreateReceivableRequest.self, from: record)
                    guard value.customerID == nil, let customer = customerByName[normalized(value.counterpartyName)] else { continue }
                    value.customerID = customer.id
                    value.counterpartyName = customer.name
                    record.payload = try encoder.encode(value)
                    changed = true
                case .payable:
                    var value = try decode(CreatePayableRequest.self, from: record)
                    guard value.customerID == nil, let customer = customerByName[normalized(value.counterpartyName)] else { continue }
                    value.customerID = customer.id
                    value.counterpartyName = customer.name
                    record.payload = try encoder.encode(value)
                    changed = true
                case .receivableCollection, .payablePayment:
                    var value = try decode(CariSettlementRequest.self, from: record)
                    guard value.customerID == nil, let customer = customerByName[normalized(value.counterpartyName)] else { continue }
                    value.customerID = customer.id
                    value.counterpartyName = customer.name
                    record.payload = try encoder.encode(value)
                    changed = true
                default:
                    break
                }
            }
        }
        if changed { try context.save() }
    }

    private func customerMatches(id: UUID?, name: String, targetID: UUID?, targetName: String) -> Bool {
        if let id, let targetID { return id == targetID }
        return normalized(name) == normalized(targetName)
    }

    private func resolveCustomer(id: UUID?, name: String) throws -> CustomerRecord {
        if let id, let customer = try decodedCustomers().first(where: { $0.id == id }) {
            return customer
        }
        return try addCustomer(name: name, phoneNumber: nil)
    }

    private func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: currentAppLocale)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func validateAmount(_ amount: Double) throws {
        guard amount > 0 else { throw LocalDataError.invalidAmount }
    }

    private func validateCounterparty(_ name: String, amount: Double) throws {
        try validateAmount(amount)
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw LocalDataError.invalidCounterpartyName }
    }

    private func validateIncome(_ value: CreateIncomeRequest) throws {
        try validateAmount(value.amount)
        if let startDate = value.startDate, let endDate = value.endDate, endDate < startDate {
            throw LocalDataError.invalidDateRange
        }
    }

    private func incomeResponse(from record: WalletRecord) throws -> IncomeResponse {
        let value = try decode(CreateIncomeRequest.self, from: record)
        return IncomeResponse(id: record.id, name: value.name, amount: value.amount, category: value.category, expectedDate: value.expectedDate, startDate: value.startDate, endDate: value.endDate, createdAt: record.createdAt)
    }

    private func closePreviousSalaries(before startDate: Date) throws {
        let previousEnd = Calendar.current.date(byAdding: .day, value: -1, to: startDate) ?? startDate
        for record in try records(.income) {
            var income = try decode(CreateIncomeRequest.self, from: record)
            let existingStart = income.startDate ?? record.createdAt
            if income.category == "salary", existingStart < startDate, income.endDate == nil || income.endDate! >= startDate {
                income.endDate = previousEnd
                income.name = "Maaş"
                record.payload = try encoder.encode(income)
            }
        }
        try context.save()
    }

    private func installmentResponse(id: UUID, value: CreateInstallmentRequest, referenceDate: Date = Date()) -> InstallmentResponse {
        let monthlyAmount = amortizedAmount(total: value.totalAmount, interestRate: value.interestRate, count: value.installmentCount)
        let elapsed = Calendar.current.dateComponents([.month], from: value.startMonth, to: referenceDate).month ?? 0
        let remaining = max(0, min(value.installmentCount, value.installmentCount - elapsed))
        return InstallmentResponse(id: id, name: value.name, totalAmount: value.totalAmount, installmentCount: value.installmentCount, monthlyAmount: monthlyAmount, remainingInstallments: remaining, interestRate: value.interestRate, startMonth: value.startMonth, dueDate: value.dueDate)
    }

    private func loanResponse(id: UUID, value: CreateLoanPaymentRequest, referenceDate: Date = Date()) -> LoanPaymentResponse {
        let monthlyAmount = amortizedAmount(total: value.totalDebt, interestRate: value.interestRate, count: value.installmentCount)
        let elapsed = Calendar.current.dateComponents([.month], from: value.startMonth, to: referenceDate).month ?? 0
        let paid = max(0, min(value.installmentCount, elapsed))
        let remaining = value.installmentCount - paid
        return LoanPaymentResponse(id: id, name: value.name, totalDebt: value.totalDebt, monthlyAmount: monthlyAmount, installmentCount: value.installmentCount, remainingInstallments: remaining, remainingDebt: monthlyAmount * Double(remaining), startMonth: value.startMonth, dueDate: value.dueDate)
    }

    private func amortizedAmount(total: Double, interestRate: Double?, count: Int) -> Double {
        guard count > 0 else { return 0 }
        guard let interestRate, interestRate > 0 else { return total / Double(count) }
        let monthlyRate = interestRate / 100
        let power = pow(1 + monthlyRate, Double(count))
        return total * monthlyRate * power / (power - 1)
    }
}
