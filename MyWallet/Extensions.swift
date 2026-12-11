import Foundation
import SwiftUI

extension Double {
    /// Geriye dönük kullanımlar için TL biçimi.
    func toTLFormat() -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.currencySymbol = "₺"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        
        return formatter.string(from: NSNumber(value: self)) ?? "\(self) ₺"
    }

    func toTLAttributedFormat(mainSize: CGFloat, fractionScale: CGFloat = 0.72) -> AttributedString {
        var result = AttributedString(toTLFormat())
        let fractionSeparator = Locale(identifier: "tr_TR").decimalSeparator ?? ","

        if let separatorRange = result.range(of: fractionSeparator) {
            let fractionStart = separatorRange.upperBound
            result[fractionStart..<result.endIndex].font = .system(size: mainSize * fractionScale, weight: .semibold, design: .rounded)
            result[fractionStart..<result.endIndex].baselineOffset = -mainSize * 0.04
        }

        return result
    }
}

struct MoneyText: View {
    let amount: Double
    var fontSize: CGFloat
    var weight: Font.Weight = .bold
    var color: Color = .brandText
    @ScaledMetric(relativeTo: .body) private var scaledFontSize: CGFloat = 16

    init(amount: Double, fontSize: CGFloat, weight: Font.Weight = .bold, color: Color = .brandText) {
        self.amount = amount
        self.fontSize = fontSize
        self.weight = weight
        self.color = color
        _scaledFontSize = ScaledMetric(wrappedValue: fontSize, relativeTo: .body)
    }

    var body: some View {
        Text(attributedAmount)
            .font(.system(size: scaledFontSize, weight: weight, design: .rounded))
            .foregroundColor(color)
            .lineLimit(1)
            .minimumScaleFactor(0.52)
            .allowsTightening(true)
            .layoutPriority(1)
    }

    private var attributedAmount: AttributedString {
        let formatted = appMoneyFormatted(amount)
        var result = AttributedString(formatted)
        let languageCode = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.tr.rawValue
        let localeIdentifier = AppLanguage(rawValue: languageCode)?.localeIdentifier ?? "tr_TR"
        let fractionSeparator = Locale(identifier: localeIdentifier).decimalSeparator ?? ","

        if let separatorRange = result.range(of: fractionSeparator) {
            let fractionStart = separatorRange.upperBound
            result[fractionStart..<result.endIndex].font = .system(size: scaledFontSize * 0.72, weight: .semibold, design: .rounded)
            result[fractionStart..<result.endIndex].baselineOffset = -scaledFontSize * 0.04
        }
        return result
    }
}

func appMoneyFormatted(_ amount: Double) -> String {
    amount.formatted(
        .currency(code: "TRY")
            .locale(currentAppLocale)
            .precision(.fractionLength(2))
    )
}

/// Standart SwiftUI `DatePicker(.compact)` bileşeni, bir gün seçildikten sonra
/// açık kalmaya devam edip yalnızca dışarı dokunulunca kapanıyor. Bu bileşen ise
/// takvimi bir popover içinde gösterir ve gün seçilir seçilmez otomatik kapanır.
struct AutoCloseDateField: View {
    let title: String
    @Binding var date: Date
    var range: ClosedRange<Date>? = nil

    @State private var showingPicker = false
    @State private var draft = Date()

    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.brandText)

            Spacer()

            Button {
                draft = date
                showingPicker = true
            } label: {
                Text(date.appFormatted(dateStyle: .medium))
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(.brandText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.brandText.opacity(0.08))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingPicker) {
                Group {
                    if let range {
                        DatePicker(title, selection: $draft, in: range, displayedComponents: .date)
                    } else {
                        DatePicker(title, selection: $draft, displayedComponents: .date)
                    }
                }
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding()
                .frame(minWidth: 320, minHeight: 380)
                .presentationCompactAdaptation(.popover)
                .onChange(of: draft) { _, newValue in
                    date = newValue
                    showingPicker = false
                }
            }
        }
    }
}
