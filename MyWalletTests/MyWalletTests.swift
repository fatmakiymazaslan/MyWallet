import XCTest
@testable import MyWallet

@MainActor
final class MyWalletTests: XCTestCase {
    private let store = WalletStore.shared

    override func setUpWithError() throws {
        try store.deleteAll()
        clearRecordState()
    }

    override func tearDownWithError() throws {
        try store.deleteAll()
        clearRecordState()
    }

    func testIncomeIsStoredUpdatedAndDeletedLocally() throws {
        let start = Date(timeIntervalSince1970: 1_725_148_800)
        let created = try store.addIncome(CreateIncomeRequest(
            name: "Ek Gelir",
            amount: 1_250,
            category: "extra_regular",
            expectedDate: nil,
            startDate: start,
            endDate: nil
        ))

        XCTAssertEqual(try store.incomes().count, 1)
        XCTAssertEqual(try store.incomes().first?.amount, 1_250)

        _ = try store.updateIncome(
            id: created.id,
            value: CreateIncomeRequest(
                name: "Güncellenen Gelir",
                amount: 1_500,
                category: "extra_regular",
                expectedDate: nil,
                startDate: start,
                endDate: nil
            )
        )

        XCTAssertEqual(try store.incomes().first?.name, "Güncellenen Gelir")
        XCTAssertEqual(try store.incomes().first?.amount, 1_500)

        try store.delete(.income, id: created.id)
        XCTAssertTrue(try store.incomes().isEmpty)
    }

    func testSummaryUsesOnlyLocalRecords() throws {
        let calendar = Calendar.current
        let now = Date()
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1))!

        _ = try store.addIncome(CreateIncomeRequest(
            name: "Maaş",
            amount: 30_000,
            category: "salary",
            expectedDate: nil,
            startDate: monthStart,
            endDate: nil
        ))
        _ = try store.addFixedPayment(CreateFixedPaymentRequest(
            name: "Kira",
            amount: 10_000,
            startDate: monthStart,
            endDate: nil,
            dueDate: nil
        ))
        _ = try store.addSavingsGoal(CreateSavingsGoalRequest(
            name: "Acil Durum",
            monthlyTarget: 2_000,
            totalTarget: 20_000
        ))

        let summary = try LocalSummaryBuilder.build(year: year, month: month, cycleStartDay: 1)

        XCTAssertEqual(summary.totalIncome, 30_000, accuracy: 0.001)
        XCTAssertEqual(summary.totalExpenses, 12_000, accuracy: 0.001)
        XCTAssertEqual(summary.totalSavings, 2_000, accuracy: 0.001)
        XCTAssertEqual(summary.remainingBalance, 18_000, accuracy: 0.001)
        XCTAssertEqual(summary.incomeBreakdown.count, 1)
        XCTAssertEqual(summary.expenseBreakdown.count, 2)
    }

    func testDeletingAllDataClearsEveryRecordType() throws {
        _ = try store.addOneTimePayment(CreateOneTimePaymentRequest(
            name: "Alışveriş",
            amount: 500,
            date: Date(),
            dueDate: nil
        ))
        _ = try store.addSavingsGoal(CreateSavingsGoalRequest(
            name: "Tatil",
            monthlyTarget: 1_000,
            totalTarget: nil
        ))

        try store.deleteAll()

        XCTAssertTrue(try store.oneTimePayments().isEmpty)
        XCTAssertTrue(try store.savingsGoals().isEmpty)
    }

    func testPaymentDueTodayAppearsInUpcomingPayments() throws {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: today)
        let month = calendar.component(.month, from: today)

        _ = try store.addFixedPayment(CreateFixedPaymentRequest(
            name: "Bugünkü ödeme",
            amount: 750,
            startDate: now,
            endDate: nil,
            dueDate: now
        ))

        let summary = try LocalSummaryBuilder.build(year: year, month: month, cycleStartDay: 1)
        let payment = try XCTUnwrap(summary.upcomingPayments?.first { $0.name == "Bugünkü ödeme" })

        XCTAssertEqual(payment.daysRemaining, 0)
        XCTAssertEqual(payment.dueDate, today)
    }

    func testHomeViewModelBuildsTwelveMonthTrend() async {
        let calendar = Calendar.current
        let now = Date()
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        let viewModel = HomeViewModel()

        await viewModel.loadSummary(year: year, month: month, cycleStartDay: 1)

        XCTAssertEqual(viewModel.monthlyTrends.count, 12)
        XCTAssertEqual(calendar.component(.month, from: viewModel.monthlyTrends.last!.month), month)
    }

    func testExpenseUpdateKeepsRecordIdentity() throws {
        let start = Calendar.current.startOfDay(for: Date())
        let created = try store.addFixedPayment(CreateFixedPaymentRequest(
            name: "Kira",
            amount: 10_000,
            startDate: start,
            endDate: nil,
            dueDate: start
        ))

        let updated = try store.updateFixedPayment(id: created.id, value: CreateFixedPaymentRequest(
            name: "Yeni Kira",
            amount: 12_000,
            startDate: start,
            endDate: nil,
            dueDate: start
        ))

        XCTAssertEqual(try store.fixedPayments().count, 1)
        XCTAssertEqual(updated.id, created.id)
        XCTAssertEqual(try store.fixedPayments().first?.amount, 12_000)
    }

    func testBackupRestoresRecordsWithOriginalIDs() throws {
        let created = try store.addIncome(CreateIncomeRequest(
            name: "Maaş",
            amount: 40_000,
            category: "salary",
            expectedDate: nil,
            startDate: Date(),
            endDate: nil
        ))
        let backup = try WalletDataTransfer.backupDocument()

        try store.deleteAll()
        XCTAssertTrue(try store.incomes().isEmpty)

        try WalletDataTransfer.restore(from: backup.data)

        XCTAssertEqual(try store.incomes().first?.id, created.id)
        XCTAssertEqual(try store.incomes().first?.amount, 40_000)
    }

    func testCSVAndPDFExportsProduceFiles() throws {
        _ = try store.addOneTimePayment(CreateOneTimePaymentRequest(name: "Market", amount: 900, date: Date(), dueDate: nil))

        let csv = try WalletDataTransfer.csvDocument().data
        let pdf = try WalletDataTransfer.pdfDocument().data

        XCTAssertTrue(String(data: csv, encoding: .utf8)?.contains("Market") == true)
        XCTAssertTrue(pdf.starts(with: Data("%PDF".utf8)))
    }

    func testBusinessExportsContainOnlyCariRecords() throws {
        _ = try store.addIncome(CreateIncomeRequest(
            name: "Maaş",
            amount: 40_000,
            category: "salary",
            expectedDate: nil,
            startDate: Date(),
            endDate: nil
        ))
        _ = try store.addReceivable(CreateReceivableRequest(
            counterpartyName: "Örnek Müşteri",
            amount: 2_500,
            date: Date(),
            dueDate: nil,
            note: "Cari test",
            paymentMethod: .transfer
        ))

        let csv = try WalletDataTransfer.csvDocument(mode: .business).data
        let text = try XCTUnwrap(String(data: csv, encoding: .utf8))
        let pdf = try WalletDataTransfer.pdfDocument(mode: .business).data

        XCTAssertTrue(text.contains("Örnek Müşteri"))
        XCTAssertTrue(text.contains("Cari test"))
        XCTAssertFalse(text.contains("Maaş"))
        XCTAssertTrue(pdf.starts(with: Data("%PDF".utf8)))
    }

    func testReceivableCollectionReducesBalanceAndDeletionRestoresIt() throws {
        let receivable = try store.addReceivable(CreateReceivableRequest(
            counterpartyName: "Test Müşteri",
            amount: 1_000,
            date: Date(),
            dueDate: Date(),
            note: nil,
            paymentMethod: .transfer
        ))

        let collection = try store.addReceivableCollection(CariSettlementRequest(
            counterpartyName: "Test Müşteri",
            customerID: receivable.customerID,
            amount: 400,
            date: Date(),
            paymentMethod: .cash,
            note: nil
        ))

        XCTAssertEqual(try XCTUnwrap(store.receivables().first).remainingAmount, 600, accuracy: 0.001)
        XCTAssertFalse(try XCTUnwrap(store.receivables().first).isSettled)

        try store.deleteReceivableCollection(id: collection.id)

        XCTAssertEqual(try XCTUnwrap(store.receivables().first).remainingAmount, 1_000, accuracy: 0.001)
        XCTAssertFalse(try XCTUnwrap(store.receivables().first).isSettled)
    }

    func testPayablePaymentCannotExceedOutstandingBalance() throws {
        let payable = try store.addPayable(CreatePayableRequest(
            counterpartyName: "Test Tedarikçi",
            amount: 750,
            date: Date(),
            dueDate: Date(),
            note: nil,
            paymentMethod: .card
        ))

        XCTAssertThrowsError(try store.addPayablePayment(CariSettlementRequest(
            counterpartyName: "Test Tedarikçi",
            customerID: payable.customerID,
            amount: 751,
            date: Date(),
            paymentMethod: .card,
            note: nil
        ))) { error in
            guard case LocalDataError.amountExceedsOutstanding = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }

        XCTAssertEqual(try XCTUnwrap(store.payables().first).remainingAmount, 750, accuracy: 0.001)
        XCTAssertTrue(try store.payablePayments().isEmpty)
    }

    private func clearRecordState() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("skippedSavingsGoal") || key.hasPrefix("paidExpenseIDs") {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
