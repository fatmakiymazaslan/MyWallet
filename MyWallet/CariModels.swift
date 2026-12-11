import Foundation

enum CariPaymentMethod: String, Codable, CaseIterable, Identifiable {
    case cash
    case card
    case transfer
    case cheque

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cash: return appLocalized("Nakit")
        case .card: return appLocalized("Kart")
        case .transfer: return appLocalized("Havale")
        case .cheque: return appLocalized("Çek")
        }
    }

    var icon: String {
        switch self {
        case .cash: return "banknote.fill"
        case .card: return "creditcard.fill"
        case .transfer: return "arrow.left.arrow.right.circle.fill"
        case .cheque: return "doc.text.fill"
        }
    }
}

enum CariRecordStatusFilter: String, CaseIterable, Identifiable {
    case all
    case open
    case overdue
    case settled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return appLocalized("Tümü")
        case .open: return appLocalized("Açık")
        case .overdue: return appLocalized("Vadesi Geçen")
        case .settled: return appLocalized("Kapalı")
        }
    }
}

enum CariPaymentMethodFilter: String, CaseIterable, Identifiable {
    case all
    case cash
    case card
    case transfer
    case cheque

    var id: String { rawValue }

    var title: String {
        method?.title ?? appLocalized("Tüm Ödeme Türleri")
    }

    var method: CariPaymentMethod? {
        switch self {
        case .all: return nil
        case .cash: return .cash
        case .card: return .card
        case .transfer: return .transfer
        case .cheque: return .cheque
        }
    }
}

struct CustomerRecord: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var phoneNumber: String?
    var createdAt: Date = Date()
}

struct CariSettlementAllocation: Codable, Hashable {
    var sourceID: UUID
    var amount: Double
}

struct CariSettlementRequest: Codable {
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var paymentMethod: CariPaymentMethod
    var note: String?
    var allocations: [CariSettlementAllocation]? = nil
}

struct CariSettlementResponse: Identifiable {
    var id: UUID
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var paymentMethod: CariPaymentMethod
    var note: String?
    var createdAt: Date
}

struct CreateReceivableRequest: Codable {
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var dueDate: Date?
    var note: String?
    var isSettled: Bool = false
    var paymentMethod: CariPaymentMethod? = nil
    var remainingAmount: Double? = nil
}

struct ReceivableResponse: Decodable, Identifiable {
    var id: UUID
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var dueDate: Date?
    var note: String?
    var isSettled: Bool
    var createdAt: Date? = nil
    var paymentMethod: CariPaymentMethod? = nil
    var remainingAmount: Double
}

struct CreatePayableRequest: Codable {
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var dueDate: Date?
    var note: String?
    var isSettled: Bool = false
    var paymentMethod: CariPaymentMethod? = nil
    var remainingAmount: Double? = nil
}

struct PayableResponse: Decodable, Identifiable {
    var id: UUID
    var counterpartyName: String
    var customerID: UUID? = nil
    var amount: Double
    var date: Date
    var dueDate: Date?
    var note: String?
    var isSettled: Bool
    var createdAt: Date? = nil
    var paymentMethod: CariPaymentMethod? = nil
    var remainingAmount: Double
}
