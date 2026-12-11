import SwiftUI
import UIKit

extension Color {
    static let brandPrimary = Color(red: 0.29, green: 0.36, blue: 0.95)
    static let brandSecondary = Color(red: 0.18, green: 0.80, blue: 0.60)
    static let brandBackground = adaptiveColor(
        light: UIColor(red: 0.95, green: 0.97, blue: 1.00, alpha: 1),
        dark: UIColor(red: 0.06, green: 0.07, blue: 0.12, alpha: 1)
    )
    static let brandCard = adaptiveColor(
        light: UIColor(red: 1.00, green: 1.00, blue: 1.00, alpha: 0.94),
        dark: UIColor(red: 0.11, green: 0.12, blue: 0.19, alpha: 1)
    )
    static let brandText = adaptiveColor(
        light: UIColor(red: 0.08, green: 0.10, blue: 0.17, alpha: 1),
        dark: .white
    )
    static let brandTextOnAccent = Color(red: 0.035, green: 0.055, blue: 0.11)

    private static func adaptiveColor(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

struct PremiumBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [
                        Color(red: 0.035, green: 0.055, blue: 0.14),
                        Color(red: 0.08, green: 0.06, blue: 0.20),
                        Color(red: 0.025, green: 0.12, blue: 0.14)
                    ]
                    : [
                        Color(red: 0.94, green: 0.97, blue: 1.00),
                        Color(red: 0.97, green: 0.94, blue: 1.00),
                        Color(red: 0.91, green: 0.99, blue: 0.97)
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.brandPrimary.opacity(colorScheme == .dark ? 0.22 : 0.12))
                .frame(width: 330, height: 330)
                .blur(radius: 80)
                .offset(x: -150, y: -280)

            Circle()
                .fill(Color.brandSecondary.opacity(colorScheme == .dark ? 0.16 : 0.10))
                .frame(width: 300, height: 300)
                .blur(radius: 90)
                .offset(x: 170, y: 260)
        }
        .ignoresSafeArea()
    }
}
