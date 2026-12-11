import SwiftUI

private struct OnboardingPage {
    let icon: String
    let title: String
    let description: String
    let accent: Color
}

struct OnboardingView: View {
    @AppStorage(AppStorageKey.accountMode) private var accountModeRaw = AppAccountMode.personal.rawValue
    @AppStorage(AppStorageKey.hasCompletedOnboarding) private var hasCompletedOnboarding = false
    @State private var currentPage = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            icon: "wallet.pass.fill",
            title: "MyWallet'a Hoş Geldiniz",
            description: "Gelir, gider ve birikimlerinizi kolayca takip edin — tamamen cihazınızda, hiçbir sunucuya gönderilmeden.",
            accent: .brandSecondary
        ),
        OnboardingPage(
            icon: "person.crop.circle.fill",
            title: "Bireysel Cüzdan",
            description: "Maaşınızı, faturalarınızı, taksitlerinizi, kredi ödemelerinizi ve birikim hedeflerinizi tek yerden yönetin.",
            accent: .brandPrimary
        ),
        OnboardingPage(
            icon: "building.2.crop.circle.fill",
            title: "Ticari Cüzdan",
            description: "İşinizle ilgili alacaklarınızı ve borçlarınızı kişi ya da firma bazında takip edin, vadeleri kaçırmayın.",
            accent: Color(red: 0.94, green: 0.38, blue: 0.38)
        ),
        OnboardingPage(
            icon: "lock.shield.fill",
            title: "Verileriniz Cihazınızda",
            description: "Tüm kayıtlar sadece telefonunuzda saklanır. İstediğiniz zaman yedekleyebilir veya silebilirsiniz.",
            accent: .brandSecondary
        )
    ]

    var body: some View {
        ZStack {
            PremiumBackground()

            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                    onboardingPageView(page)
                        .tag(index)
                }

                selectionPageView
                    .tag(pages.count)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut, value: currentPage)

            if currentPage < pages.count {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            withAnimation { currentPage = pages.count }
                        } label: {
                            Text("Atla")
                                .font(.footnote.bold())
                                .foregroundColor(.brandText.opacity(0.55))
                        }
                        .padding(.top, 16)
                        .padding(.trailing, 20)
                    }
                    Spacer()
                }
            }

            if currentPage < pages.count {
                VStack {
                    Spacer()
                    pageIndicator
                        .padding(.bottom, 18)
                    continueButton
                        .padding(.horizontal, 24)
                        .padding(.bottom, 40)
                }
            }
        }
    }

    private func onboardingPageView(_ page: OnboardingPage) -> some View {
        VStack(spacing: 22) {
            Spacer()

            ZStack {
                Circle()
                    .fill(page.accent.opacity(0.14))
                    .frame(width: 140, height: 140)
                Image(systemName: page.icon)
                    .font(.system(size: 56))
                    .foregroundColor(page.accent)
            }

            Text(page.title)
                .font(.title2.bold())
                .foregroundColor(.brandText)
                .multilineTextAlignment(.center)

            Text(page.description)
                .font(.subheadline)
                .foregroundColor(.brandText.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
            Spacer()
        }
    }

    private var pageIndicator: some View {
        HStack(spacing: 6) {
            ForEach(0..<(pages.count + 1), id: \.self) { index in
                Capsule()
                    .fill(index == currentPage ? Color.brandSecondary : Color.brandText.opacity(0.2))
                    .frame(width: index == currentPage ? 18 : 6, height: 6)
            }
        }
    }

    private var continueButton: some View {
        Button {
            withAnimation { currentPage += 1 }
        } label: {
            Text("Devam")
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.brandPrimary)
                .cornerRadius(14)
        }
    }

    private var selectionPageView: some View {
        VStack(spacing: 24) {
            Spacer()

            Text("Nasıl başlamak istersiniz?")
                .font(.title2.bold())
                .foregroundColor(.brandText)
                .multilineTextAlignment(.center)

            Text("Dilediğiniz zaman Ayarlar'dan diğerine geçiş yapabilirsiniz.")
                .font(.footnote)
                .foregroundColor(.brandText.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            HStack(spacing: 16) {
                modeCard(mode: .personal, subtitle: "Kişisel gelir, gider ve birikim takibi")
                modeCard(mode: .business, subtitle: "Alacak ve borç takibi, kişi/firma bazlı")
            }
            .padding(.horizontal, 20)

            Spacer()
            Spacer()
        }
    }

    private func modeCard(mode: AppAccountMode, subtitle: String) -> some View {
        Button {
            accountModeRaw = mode.rawValue
            AppFeedback.success(appLocalized("Hazırsınız!"))
            withAnimation { hasCompletedOnboarding = true }
        } label: {
            VStack(spacing: 12) {
                Image(systemName: mode.icon)
                    .font(.system(size: 34))
                    .foregroundColor(.brandSecondary)
                Text(mode.title)
                    .font(.headline)
                    .foregroundColor(.brandText)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.brandText.opacity(0.5))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .padding(16)
            .background(Color.brandCard)
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.brandText.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    OnboardingView()
}
