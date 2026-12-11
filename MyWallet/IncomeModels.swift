import Foundation

struct CreateIncomeRequest: Codable {
    var name: String
    var amount: Double
    var category: String
    var expectedDate: Date?
    var startDate: Date?
    var endDate: Date?
}

struct IncomeResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var amount: Double
    var category: String
    var expectedDate: Date?
    var startDate: Date?
    var endDate: Date?
    var createdAt: Date? = nil
}
