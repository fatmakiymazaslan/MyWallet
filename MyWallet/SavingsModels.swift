import Foundation

struct CreateSavingsGoalRequest: Codable {
    var name: String
    var monthlyTarget: Double
    var totalTarget: Double?
}

struct SavingsGoalResponse: Decodable, Identifiable {
    var id: UUID
    var name: String
    var monthlyTarget: Double
    var totalTarget: Double?
    var progress: Double
    var isSkippedThisMonth = false
    var createdAt: Date? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, monthlyTarget, totalTarget, progress, createdAt
    }
}

enum SavingsSkipStore {
    private static let prefix = "skippedSavingsGoalIDs"
    private static let namesPrefix = "skippedSavingsGoalNames"

    static func monthKey(for date: Date = Date()) -> String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        return String(format: "%04d-%02d", year, month)
    }

    static func skippedIDs(for monthKey: String = monthKey()) -> Set<UUID> {
        let rawValues = UserDefaults.standard.stringArray(forKey: storageKey(monthKey)) ?? []
        return Set(rawValues.compactMap(UUID.init(uuidString:)))
    }

    static func isSkipped(goalID: UUID, monthKey: String = monthKey()) -> Bool {
        skippedIDs(for: monthKey).contains(goalID)
    }

    static func skippedNames(for monthKey: String = monthKey()) -> Set<String> {
        let rawValues = UserDefaults.standard.stringArray(forKey: namesStorageKey(monthKey)) ?? []
        return Set(rawValues)
    }

    static func setSkipped(_ skipped: Bool, goalID: UUID, goalName: String, monthKey: String = monthKey()) {
        var ids = skippedIDs(for: monthKey)
        var names = skippedNames(for: monthKey)
        if skipped {
            ids.insert(goalID)
            names.insert(goalName)
        } else {
            ids.remove(goalID)
            names.remove(goalName)
        }
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: storageKey(monthKey))
        UserDefaults.standard.set(Array(names), forKey: namesStorageKey(monthKey))
    }

    private static func storageKey(_ monthKey: String) -> String {
        "\(prefix).\(monthKey)"
    }

    private static func namesStorageKey(_ monthKey: String) -> String {
        "\(namesPrefix).\(monthKey)"
    }
}
