import Foundation

struct MonthSummaryResponse: Decodable {
    var year: Int
    var month: Int
    var totalIncome: Double
    var totalExpenses: Double
    var remainingBalance: Double
    var totalSavings: Double 
    var earliestRecordDate: Date?
    var upcomingPayments: [UpcomingPaymentItem]?
    var overduePayments: [UpcomingPaymentItem]?
    var incomeBreakdown: [BreakdownItem]
    var expenseBreakdown: [BreakdownItem]
}

struct UpcomingPaymentItem: Decodable, Identifiable {
    private let fallbackID = UUID()
    var recordID: UUID?
    var category: String
    var name: String
    var amount: Double
    var dueDate: Date
    var daysRemaining: Int

    var id: UUID {
        recordID ?? fallbackID
    }

    enum CodingKeys: String, CodingKey {
        case recordID = "id"
        case category, name, amount, dueDate, daysRemaining
    }

    init(recordID: UUID?, category: String, name: String, amount: Double, dueDate: Date, daysRemaining: Int) {
        self.recordID = recordID
        self.category = category
        self.name = name
        self.amount = amount
        self.dueDate = dueDate
        self.daysRemaining = daysRemaining
    }
}

struct BreakdownItem: Decodable, Identifiable {
    private let fallbackID = UUID()
    var recordID: UUID?
    var category: String
    var name: String
    var amount: Double
    var expectedDate: Date?
    var startDate: Date?
    var endDate: Date?
    var date: Date?
    var totalAmount: Double?
    var totalTarget: Double?
    var progress: Double?
    var installmentCount: Int?
    var interestRate: Double?
    var remainingInstallments: Int?
    var startMonth: Date?
    var dueDate: Date?

    var id: UUID {
        recordID ?? fallbackID
    }

    enum CodingKeys: String, CodingKey {
        case recordID = "id"
        case category, name, amount, expectedDate, startDate, endDate, date, totalAmount, totalTarget, progress, installmentCount, interestRate, remainingInstallments, startMonth, dueDate
    }

    init(
        recordID: UUID? = nil,
        category: String,
        name: String,
        amount: Double,
        expectedDate: Date? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        date: Date? = nil,
        totalAmount: Double? = nil,
        totalTarget: Double? = nil,
        progress: Double? = nil,
        installmentCount: Int? = nil,
        interestRate: Double? = nil,
        remainingInstallments: Int? = nil,
        startMonth: Date? = nil,
        dueDate: Date? = nil
    ) {
        self.recordID = recordID
        self.category = category
        self.name = name
        self.amount = amount
        self.expectedDate = expectedDate
        self.startDate = startDate
        self.endDate = endDate
        self.date = date
        self.totalAmount = totalAmount
        self.totalTarget = totalTarget
        self.progress = progress
        self.installmentCount = installmentCount
        self.interestRate = interestRate
        self.remainingInstallments = remainingInstallments
        self.startMonth = startMonth
        self.dueDate = dueDate
    }
}
