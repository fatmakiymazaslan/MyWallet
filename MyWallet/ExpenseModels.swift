import Foundation

extension Notification.Name {
    static let expensePaymentStatusChanged = Notification.Name("expensePaymentStatusChanged")
}

enum ExpensePaymentStore {
    private static let prefix = "paidExpenseIDs"

    static func monthKey(for date: Date = Date()) -> String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        return String(format: "%04d-%02d", year, month)
    }

    static func paidIDs(for monthKey: String = monthKey()) -> Set<UUID> {
        let values = UserDefaults.standard.stringArray(forKey: storageKey(monthKey)) ?? []
        return Set(values.compactMap(UUID.init(uuidString:)))
    }

    static func isPaid(expenseID: UUID, monthKey: String = monthKey()) -> Bool {
        paidIDs(for: monthKey).contains(expenseID)
    }

    static func setPaid(_ paid: Bool, expenseID: UUID, monthKey: String = monthKey()) {
        var ids = paidIDs(for: monthKey)
        if paid {
            ids.insert(expenseID)
        } else {
            ids.remove(expenseID)
        }
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: storageKey(monthKey))
        NotificationCenter.default.post(name: .expensePaymentStatusChanged, object: nil)
    }

    private static func storageKey(_ monthKey: String) -> String {
        "\(prefix).\(monthKey)"
    }
}

struct CreateFixedPaymentRequest: Codable {
    var name: String
    var amount: Double
    var startDate: Date
    var endDate: Date?
    var dueDate: Date?
}

struct FixedPaymentResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var amount: Double
    var startDate: Date
    var endDate: Date?
    var dueDate: Date?
}

struct CreateInstallmentRequest: Codable {
    var name: String
    var totalAmount: Double
    var interestRate: Double?
    var installmentCount: Int
    var startMonth: Date
    var dueDate: Date?
}

struct InstallmentResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var totalAmount: Double
    var installmentCount: Int
    var monthlyAmount: Double
    var remainingInstallments: Int
    var interestRate: Double?
    var startMonth: Date
    var dueDate: Date?
}

struct CreateLoanPaymentRequest: Codable {
    var name: String
    var totalDebt: Double
    var monthlyAmount: Double
    var interestRate: Double?
    var installmentCount: Int
    var startMonth: Date
    var dueDate: Date?
}

struct LoanPaymentResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var totalDebt: Double
    var monthlyAmount: Double
    var installmentCount: Int
    var remainingInstallments: Int
    var remainingDebt: Double
    var startMonth: Date
    var dueDate: Date?
}

struct CreateOneTimePaymentRequest: Codable {
    var name: String
    var amount: Double
    var date: Date
    var dueDate: Date?
}

struct OneTimePaymentResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var amount: Double
    var date: Date
    var dueDate: Date?
}

struct CreateExceptionPaymentRequest: Codable {
    var name: String
    var amount: Double
    var startDate: Date
    var endDate: Date
    var dueDate: Date?
}

struct ExceptionPaymentResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var amount: Double
    var startDate: Date
    var endDate: Date
    var dueDate: Date?
}

enum ExpenseCategory: String, CaseIterable, Identifiable {
    case fixed
    case bill
    case installment
    case loan
    case oneTime
    case exception

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fixed: return appLocalized("Sabit Giderler")
        case .bill: return appLocalized("Faturalar")
        case .installment: return appLocalized("Taksitler")
        case .loan: return appLocalized("Kredi Ödemeleri")
        case .oneTime: return appLocalized("Tek Seferlik")
        case .exception: return appLocalized("Diğer")
        }
    }

    var icon: String {
        switch self {
        case .fixed: return "repeat.circle.fill"
        case .bill: return "doc.text.fill"
        case .installment: return "creditcard.fill"
        case .loan: return "building.columns.fill"
        case .oneTime: return "cart.fill"
        case .exception: return "ellipsis.circle.fill"
        }
    }
}

enum ExpenseDisplayName {
    static let billPrefix = "[Fatura] "

    static func storedBillName(_ name: String) -> String {
        name.hasPrefix(billPrefix) ? name : billPrefix + name
    }

    static func displayName(_ name: String) -> String {
        name.hasPrefix(billPrefix) ? String(name.dropFirst(billPrefix.count)) : name
    }

    static func isBill(_ name: String) -> Bool {
        name.hasPrefix(billPrefix)
    }
}
