import SwiftUI

struct CariHomeView: View {
    @StateObject private var viewModel = CariHomeViewModel()
    @StateObject private var receivableViewModel = ReceivableViewModel()
    @StateObject private var payableViewModel = PayableViewModel()
    var openReceivables: () -> Void = {}
    var openPayables: () -> Void = {}
    private let debtColor = Color(red: 0.94, green: 0.38, blue: 0.38)
    @State private var showingAccountInsights = true
    @State private var selectedDate = Date()
    @State private var pickerDate = Date()
    @State private var showingMonthPicker = false
    @State private var showingQuickActions = false
    @State private var showingQuickReceivable = false
    @State private var showingQuickPayable = false
    @State private var showingQuickCollection = false
    @State private var showingQuickPayment = false
    @State private var selectedOverdueReceivable: ReceivableResponse?
    @State private var selectedOverduePayable: PayableResponse?
    private let calendar = Calendar.current
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                if viewModel.isLoading {
                    ProgressView().tint(.brandText)
                } else {
                    ScrollView {
                        VStack(spacing: 20) {
                            monthPickerView

                            if !viewModel.hasAnyData {
                                emptyState
                            } else {
                                netBalanceCard
                                totalsRow

                                if !viewModel.overdueItems.isEmpty {
                                    overdueSection
                                }

                                if viewModel.monthHasActivity(selectedDate) {
                                    accountInsightsSection
                                } else {
                                    emptyMonthState
                                }

                                if !selectedMonthUpcomingItems.isEmpty {
                                    upcomingSection
                                }

                                if !viewModel.counterpartyBalances.isEmpty {
                                    counterpartySection
                                }
                            }
                        }
                        .padding(20)
                        .padding(.bottom, 64)
                    }
                }

                quickActionMenu
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 16)
                    .padding(.bottom, 14)
                    .zIndex(10)
            }
        }
        .task { await loadAllData() }
        .onReceive(NotificationCenter.default.publisher(for: .walletDataChanged)) { _ in
            Task { await loadAllData() }
        }
        .sheet(isPresented: $showingMonthPicker) {
            NavigationStack {
                ZStack {
                    PremiumBackground()
                    DatePicker(
                        "Ay seç",
                        selection: $pickerDate,
                        in: earliestAllowedMonth...,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .padding()
                }
                .navigationTitle("Ay Seç")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("İptal") { showingMonthPicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Git") {
                            selectedDate = startOfMonth(pickerDate)
                            showingMonthPicker = false
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showingQuickReceivable, onDismiss: refreshAfterQuickAction) {
            AddReceivableSheet(viewModel: receivableViewModel, editItem: nil)
        }
        .sheet(isPresented: $showingQuickPayable, onDismiss: refreshAfterQuickAction) {
            AddPayableSheet(viewModel: payableViewModel, editItem: nil)
        }
        .sheet(isPresented: $showingQuickCollection, onDismiss: refreshAfterQuickAction) {
            AddSettlementSheet(
                title: "Alacak Tahsilatı Ekle",
                actionTitle: "Tahsilatı Kaydet",
                customers: receivableViewModel.groupedByCounterparty.filter { $0.total > 0.005 }.map(\.name),
                accent: .brandSecondary
            ) { name, amount, date, method, note in
                await receivableViewModel.addCollection(counterpartyName: name, amount: amount, date: date, paymentMethod: method, note: note)
            }
        }
        .sheet(isPresented: $showingQuickPayment, onDismiss: refreshAfterQuickAction) {
            AddSettlementSheet(
                title: "Borç Ödemesi Ekle",
                actionTitle: "Ödemeyi Kaydet",
                customers: payableViewModel.groupedByCounterparty.filter { $0.total > 0.005 }.map(\.name),
                accent: debtColor
            ) { name, amount, date, method, note in
                await payableViewModel.addPayment(counterpartyName: name, amount: amount, date: date, paymentMethod: method, note: note)
            }
        }
        .sheet(item: $selectedOverdueReceivable, onDismiss: refreshAfterQuickAction) { item in
            AddReceivableSheet(viewModel: receivableViewModel, editItem: item)
        }
        .sheet(item: $selectedOverduePayable, onDismiss: refreshAfterQuickAction) { item in
            AddPayableSheet(viewModel: payableViewModel, editItem: item)
        }
    }

    private var quickActionMenu: some View {
        VStack(alignment: .trailing, spacing: 9) {
            if showingQuickActions {
                quickActionButton(title: "Alacak Ekle", icon: "arrow.down.circle.fill", color: .brandSecondary) {
                    closeQuickActions()
                    showingQuickReceivable = true
                }
                quickActionButton(title: "Borç Ekle", icon: "arrow.up.circle.fill", color: debtColor) {
                    closeQuickActions()
                    showingQuickPayable = true
                }
                if viewModel.totalReceivable > 0.005 {
                    quickActionButton(title: "Tahsilat Ekle", icon: "checkmark.circle.fill", color: .brandSecondary) {
                        closeQuickActions()
                        showingQuickCollection = true
                    }
                }
                if viewModel.totalPayable > 0.005 {
                    quickActionButton(title: "Ödeme Ekle", icon: "creditcard.fill", color: debtColor) {
                        closeQuickActions()
                        showingQuickPayment = true
                    }
                }
            }

            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                    showingQuickActions.toggle()
                }
            } label: {
                Image(systemName: showingQuickActions ? "xmark" : "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.brandTextOnAccent)
                    .frame(width: 44, height: 44)
                    .background(Color.brandSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                    .shadow(color: Color.brandSecondary.opacity(0.28), radius: 9, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(appLocalized(showingQuickActions ? "Kısayolları kapat" : "Kısayolları aç")))
        }
    }

    private func quickActionButton(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 20)
                Text(LocalizedStringKey(title))
                    .font(.footnote.bold())
                    .foregroundStyle(Color.brandText)
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Color.brandCard)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func closeQuickActions() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86)) {
            showingQuickActions = false
        }
    }

    private func refreshAfterQuickAction() {
        Task { await loadAllData() }
    }

    private func loadAllData() async {
        await viewModel.loadAll()
        await receivableViewModel.loadReceivables()
        await payableViewModel.loadPayables()
    }

    private var monthPickerView: some View {
        HStack(spacing: 20) {
            Button { changeMonth(by: -1) } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.bold())
                    .foregroundStyle(Color.brandSecondary)
                    .padding(8)
            }
            .disabled(!canGoToPreviousMonth)
            .opacity(canGoToPreviousMonth ? 1 : 0.25)

            Button {
                pickerDate = selectedDate
                showingMonthPicker = true
            } label: {
                HStack(spacing: 6) {
                    Text(monthTitle)
                        .font(.headline)
                    Image(systemName: "calendar")
                        .font(.caption.bold())
                }
                .foregroundStyle(Color.brandText)
                .frame(minWidth: 150)
            }
            .buttonStyle(.plain)

            Button { changeMonth(by: 1) } label: {
                Image(systemName: "chevron.right")
                    .font(.title3.bold())
                    .foregroundStyle(Color.brandSecondary)
                    .padding(8)
            }
        }
        .padding(.horizontal, 8)
        .background(Color.brandCard.opacity(0.42))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = currentAppLocale
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: selectedDate).capitalized
    }

    private var earliestAllowedMonth: Date {
        let currentMonth = startOfMonth(Date())
        guard let recordMonth = viewModel.earliestRecordDate.map(startOfMonth) else { return currentMonth }
        return min(recordMonth, currentMonth)
    }

    private var canGoToPreviousMonth: Bool {
        startOfMonth(selectedDate) > earliestAllowedMonth
    }

    private func changeMonth(by value: Int) {
        guard let newDate = calendar.date(byAdding: .month, value: value, to: selectedDate),
              value >= 0 || startOfMonth(newDate) >= earliestAllowedMonth
        else { return }
        selectedDate = startOfMonth(newDate)
        AppFeedback.selection()
    }

    private func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    private var netBalanceCard: some View {
        VStack(spacing: 8) {
            Text("Net Bakiye")
                .font(.footnote)
                .foregroundColor(.brandText.opacity(0.6))
            MoneyText(amount: viewModel.netBalance, fontSize: 32, color: viewModel.netBalance >= 0 ? .brandSecondary : debtColor)
            Text(LocalizedStringKey(viewModel.netBalance >= 0 ? "Toplamda alacaklısınız" : "Toplamda borçlusunuz"))
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.4))
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color.brandCard)
        .cornerRadius(20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(appLocalized("Net Bakiye")))
        .accessibilityValue(Text(appMoneyFormatted(viewModel.netBalance)))
    }

    private var totalsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                receivableTotalCard
                payableTotalCard
            }
            VStack(spacing: 12) {
                receivableTotalCard
                payableTotalCard
            }
        }
    }

    private var receivableTotalCard: some View {
            Button(action: openReceivables) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "arrow.down.circle.fill").foregroundColor(.brandSecondary)
                        Text("Alacaklar").font(.caption).foregroundColor(.brandText.opacity(0.6))
                    }
                    MoneyText(amount: viewModel.totalReceivable, fontSize: 18, color: .brandSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.brandCard)
                .cornerRadius(16)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(appLocalized("Toplam alacak")))
            .accessibilityValue(Text(appMoneyFormatted(viewModel.totalReceivable)))
            .accessibilityHint(Text(appLocalized("Alacaklar ekranını açar")))
    }

    private var payableTotalCard: some View {
            Button(action: openPayables) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "arrow.up.circle.fill").foregroundColor(debtColor)
                        Text("Borçlar").font(.caption).foregroundColor(.brandText.opacity(0.6))
                    }
                    MoneyText(amount: viewModel.totalPayable, fontSize: 18, color: debtColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.brandCard)
                .cornerRadius(16)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(appLocalized("Toplam borç")))
            .accessibilityValue(Text(appMoneyFormatted(viewModel.totalPayable)))
            .accessibilityHint(Text(appLocalized("Borçlar ekranını açar")))
    }

    private var accountInsightsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.brandSecondary)
                Text("Hesap Özeti")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                Spacer()
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        showingAccountInsights.toggle()
                    }
                    AppFeedback.selection()
                } label: {
                    HStack(spacing: 5) {
                        Text(LocalizedStringKey(showingAccountInsights ? "Gizle" : "Göster"))
                        Image(systemName: showingAccountInsights ? "chevron.up" : "chevron.down")
                    }
                    .font(.caption.bold())
                    .foregroundStyle(Color.brandSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.brandSecondary.opacity(0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if showingAccountInsights {
                if viewModel.monthlyNewReceivable(for: selectedDate) > 0 {
                    insightRow(
                        icon: "arrow.down.circle.fill",
                        text: appLocalized("Bu ay %@ yeni alacak eklendi.", appMoneyFormatted(viewModel.monthlyNewReceivable(for: selectedDate))),
                        color: .brandSecondary
                    )
                }
                if viewModel.monthlyNewPayable(for: selectedDate) > 0 {
                    insightRow(
                        icon: "arrow.up.circle.fill",
                        text: appLocalized("Bu ay %@ yeni borç eklendi.", appMoneyFormatted(viewModel.monthlyNewPayable(for: selectedDate))),
                        color: debtColor
                    )
                }
                if viewModel.monthlyCollections(for: selectedDate) > 0 {
                    insightRow(
                        icon: "checkmark.circle.fill",
                        text: appLocalized("Bu ay %@ tahsil edildi.", appMoneyFormatted(viewModel.monthlyCollections(for: selectedDate))),
                        color: .brandSecondary
                    )
                }
                if viewModel.monthlyPayments(for: selectedDate) > 0 {
                    insightRow(
                        icon: "creditcard.fill",
                        text: appLocalized("Bu ay %@ borç ödemesi yapıldı.", appMoneyFormatted(viewModel.monthlyPayments(for: selectedDate))),
                        color: .orange
                    )
                }
            }
        }
        .padding(16)
        .background(Color.brandCard.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func insightRow(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(text)
                .font(.caption)
                .foregroundStyle(Color.brandText.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .foregroundStyle(Color.orange)
                Text("Yaklaşan Alacak ve Ödemeler")
                    .font(.subheadline.bold())
                    .foregroundColor(.brandText)
            }

            VStack(spacing: 8) {
                ForEach(selectedMonthUpcomingItems.prefix(5)) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .foregroundColor(.brandText.opacity(0.85))
                                .font(.subheadline)
                            Text("Vade: \(item.dueDate.appFormatted())")
                                .font(.caption2)
                                .foregroundColor(.brandText.opacity(0.4))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            MoneyText(amount: item.amount, fontSize: 14, weight: .semibold, color: item.isReceivable ? .brandSecondary : debtColor)
                            Text(dueStatus(for: item.dueDate))
                                .font(.caption2.bold())
                                .foregroundStyle(dueStatusColor(for: item.dueDate))
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
                        .background(Color.brandText.opacity(0.055))
                    .cornerRadius(8)
                }
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }

    private var overdueSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.red)
                Text("Geciken Alacak ve Ödemeler")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                Spacer()
                Text("\(viewModel.overdueItems.count)")
                    .font(.caption.bold())
                    .foregroundStyle(Color.brandText)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Color.red)
                    .clipShape(Circle())
            }

            ForEach(viewModel.overdueItems.prefix(5)) { item in
                Button {
                    openOverdueDetails(item)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.isReceivable ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                            .foregroundStyle(item.isReceivable ? Color.brandSecondary : debtColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.brandText)
                            Text("\(appLocalized(item.isReceivable ? "Alacak" : "Borç")) • \(dueStatus(for: item.dueDate))")
                                .font(.caption2)
                                .foregroundStyle(Color.red.opacity(0.85))
                        }
                        Spacer()
                        MoneyText(amount: item.amount, fontSize: 14, weight: .semibold, color: .brandText)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(Color.brandText.opacity(0.3))
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.09))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(item.name))
                .accessibilityValue(Text("\(appLocalized(item.isReceivable ? "Alacak" : "Borç")), \(appMoneyFormatted(item.amount)), \(dueStatus(for: item.dueDate))"))
                .accessibilityHint(Text(appLocalized("Kayıt detaylarını açar")))
            }

            if viewModel.overdueItems.count > 5 {
                Text(appLocalized("Diğer %lld geciken kayıt alacak ve borç listelerinde görünüyor.", viewModel.overdueItems.count - 5))
                    .font(.caption2)
                    .foregroundStyle(Color.brandText.opacity(0.45))
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.red.opacity(0.22), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func openOverdueDetails(_ item: CariUpcomingItem) {
        if item.isReceivable {
            selectedOverdueReceivable = viewModel.receivables.first { $0.id == item.id }
        } else {
            selectedOverduePayable = viewModel.payables.first { $0.id == item.id }
        }
    }

    private var selectedMonthUpcomingItems: [CariUpcomingItem] {
        viewModel.upcomingItems(for: selectedDate)
    }

    private func dueStatus(for date: Date) -> String {
        if date < startOfMonth(selectedDate) {
            return "Devreden"
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dueDay = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: dueDay).day ?? 0
        switch days {
        case ..<0: return appLocalized("%lld gün gecikti", abs(days))
        case 0: return appLocalized("Bugün")
        case 1: return appLocalized("Yarın")
        default: return appLocalized("%lld gün kaldı", days)
        }
    }

    private func dueStatusColor(for date: Date) -> Color {
        if date < startOfMonth(selectedDate) { return .orange }
        let days = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: Date()),
            to: Calendar.current.startOfDay(for: date)
        ).day ?? 0
        return days < 0 ? .red : days <= 3 ? .orange : Color.brandText.opacity(0.45)
    }

    private var emptyMonthState: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.plus")
                .font(.title2)
                .foregroundStyle(Color.brandSecondary)
            Text("Bu ay için ticari hareket yok")
                .font(.subheadline.bold())
                .foregroundStyle(Color.brandText)
            Text("Genel açık bakiye yukarıda gösterilmeye devam eder. Başka bir aya geçebilir veya yeni kayıt ekleyebilirsin.")
                .font(.caption)
                .foregroundStyle(Color.brandText.opacity(0.52))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 18)
        .background(Color.brandCard.opacity(0.76))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var counterpartySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ticari Hesaplar")
                .font(.headline)
                .foregroundColor(.brandText)

            VStack(spacing: 8) {
                ForEach(viewModel.counterpartyBalances.prefix(6)) { balance in
                    HStack {
                        Text(balance.name)
                            .foregroundColor(.brandText.opacity(0.85))
                            .font(.subheadline)
                        Spacer()
                        MoneyText(amount: abs(balance.netBalance), fontSize: 14, weight: .semibold, color: balance.netBalance >= 0 ? .brandSecondary : debtColor)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
                    .background(Color.brandText.opacity(0.055))
                    .cornerRadius(8)
                }
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.brandSecondary.opacity(0.15))
                    .frame(width: 86, height: 86)
                Image(systemName: "building.2.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Color.brandSecondary)
            }
            Text("Ticari hesabını oluşturmaya başla")
                .font(.title3.bold())
                .foregroundColor(.brandText)
            Text("Müşteri ve firmalara ait alacaklarını, borçlarını, tahsilatlarını ve ödemelerini tek yerde takip et.")
                .font(.subheadline)
                .foregroundColor(.brandText.opacity(0.62))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 11) {
                Button(action: openReceivables) {
                    Label("İlk Alacağını Ekle", systemImage: "arrow.down.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.brandTextOnAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.brandSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                Button(action: openPayables) {
                    Label("İlk Borcunu Ekle", systemImage: "arrow.up.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.brandText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.brandPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }

            Label("Tüm kayıtların yalnızca bu cihazda saklanır.", systemImage: "lock.shield.fill")
                .font(.caption)
                .foregroundStyle(Color.brandText.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color.brandCard.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.brandSecondary.opacity(0.14), lineWidth: 1)
        }
        .padding(.top, 8)
    }
}

#Preview {
    CariHomeView()
}
