import SwiftUI
import UIKit

enum AmountParser {
    static func parse(_ text: String) -> Double? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }

        while let last = value.last, last == "," || last == "." {
            value.removeLast()
        }
        guard !value.isEmpty else { return nil }

        if let number = parseWithLocale(value, locale: Locale(identifier: "tr_TR")) {
            return number
        }
        if let number = parseWithLocale(value, locale: Locale(identifier: "en_US_POSIX")) {
            return number
        }

        if value.contains(",") {
            let normalized = value
                .replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: ".")
            return Double(normalized)
        }

        let dotCount = value.filter { $0 == "." }.count
        if dotCount > 1 {
            return Double(value.replacingOccurrences(of: ".", with: ""))
        }

        return Double(value)
    }

    static func isValidPositive(_ text: String) -> Bool {
        guard let value = parse(text), value > 0 else { return false }
        return true
    }

    private static func parseWithLocale(_ text: String, locale: Locale) -> Double? {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = locale
        return formatter.number(from: text)?.doubleValue
    }
}

struct AmountTextField: View {
    var placeholder: String
    @Binding var text: String

    var body: some View {
        TextField("", text: $text, prompt: Text(LocalizedStringKey(placeholder)).foregroundColor(.brandText.opacity(0.55)))
            // .decimalPad yerine sayıların, nokta ve virgülün hazır bulunduğu klavye düzeni
            .keyboardType(.numbersAndPunctuation)
            .padding(14)
            .background(Color.brandCard)
            .cornerRadius(12)
            .foregroundColor(.brandText)
            .onChange(of: text) { _, newValue in
                // Sadece sayı, nokta ve virgül girilmesine izin veriyoruz
                let filtered = newValue.filter { "0123456789.,".contains($0) }
                if filtered != newValue {
                    text = filtered
                }
            }
    }
}
