import SwiftUI
import Charts

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @StateObject private var incomeEditorViewModel = IncomeViewModel()
    @StateObject private var expenseEditorViewModel = ExpenseViewModel()
    @StateObject private var savingsEditorViewModel = SavingsViewModel()
    @AppStorage("cycleStartDay") private var cycleStartDay = 1
    var openIncome: () -> Void = {}
    var openExpense: () -> Void = {}
    private let calendar = Calendar.current

    // Kullanıcının seçtiği mevcut tarihi hafızada tutuyoruz
    @State private var selectedDate = Date()
    @State private var showingMonthPicker = false
    @State private var pickerDate = Date()
    @State private var selectedIncome: IncomeResponse?
    @State private var selectedExpense: SelectedEditItem?
    @State private var selectedSavingsGoal: SavingsGoalResponse?
    @State private var showingQuickActions = false
    @State private var showingQuickIncome = false
    @State private var showingQuickExpense = false
    @State private var showingQuickSavings = false
    @State private var showingBudgetInsights = false

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()

                ScrollView {
                    VStack(spacing: 20) {
                    // Tarih Değiştirme Okları ve Başlık
                    monthPickerView
                        .padding(.top, 12)

                    if viewModel.isLoading {
                        ProgressView().tint(.brandText).padding(.top, 60)
                    } else if let summary = viewModel.summary {
                        if isFirstRunEmpty(summary) {
                            firstRunEmptyState
                        } else {
                            balanceCard(summary: summary)

                            budgetInsightsSection(summary)

                            if summary.totalIncome > 0 || summary.totalExpenses > 0 {
                                monthlyPieSection(summary: summary)
                            }

                            if let overduePayments = summary.overduePayments, !overduePayments.isEmpty {
                                overdueExpensesSection(overduePayments)
                            }

                            if let upcomingPayments = summary.upcomingPayments, !upcomingPayments.isEmpty {
                                upcomingPaymentsSection(upcomingPayments)
                            }

                            if summary.incomeBreakdown.isEmpty && summary.expenseBreakdown.isEmpty {
                                emptyMonthState
                            } else {
                                VStack(alignment: .leading, spacing: 20) {
                                    if !summary.incomeBreakdown.isEmpty {
                                        breakdownSection(title: "Gelirler", items: summary.incomeBreakdown, positive: true)
                                    }
                                    if !summary.expenseBreakdown.isEmpty {
                                        breakdownSection(title: "Giderler", items: summary.expenseBreakdown, positive: false)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }
                    } else if let error = viewModel.errorMessage {
                        Text(error)
                            .foregroundColor(.red.opacity(0.9))
                            .padding(.top, 60)
                    }
                    }
                    .padding(.bottom, 76)
                }

                if let summary = viewModel.summary, !isFirstRunEmpty(summary) {
                    quickActionMenu
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 16)
                        .padding(.bottom, 14)
                        .zIndex(10)
                }
            }
        }
        // Sayfa ilk açıldığında seçili aya göre verileri getirir
        .task {
            await fetchSummaryForSelectedDate()
        }
        .onChange(of: cycleStartDay) { _, _ in
            Task { await fetchSummaryForSelectedDate() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .expensePaymentStatusChanged)) { _ in
            Task { await fetchSummaryForSelectedDate() }
        }
        .sheet(item: $selectedIncome, onDismiss: refreshSummaryAfterEdit) { income in
            AddIncomeSheet(
                viewModel: incomeEditorViewModel,
                category: income.category,
                categoryTitle: incomeCategoryTitle(for: income.category),
                editIncome: income
            )
        }
        .sheet(item: $selectedExpense, onDismiss: refreshSummaryAfterEdit) { item in
            AddExpenseSheet(
                viewModel: expenseEditorViewModel,
                category: item.category,
                editItem: item
            )
        }
        .sheet(item: $selectedSavingsGoal, onDismiss: refreshSummaryAfterEdit) { goal in
            AddSavingsGoalSheet(viewModel: savingsEditorViewModel, editGoal: goal)
        }
        .sheet(isPresented: $showingQuickIncome, onDismiss: refreshSummaryAfterEdit) {
            AddIncomeSheet(
                viewModel: incomeEditorViewModel,
                category: "other",
                categoryTitle: "Diğer Gelirler",
                editIncome: nil
            )
        }
        .sheet(isPresented: $showingQuickExpense, onDismiss: refreshSummaryAfterEdit) {
            AddExpenseSheet(
                viewModel: expenseEditorViewModel,
                category: .oneTime,
                editItem: nil
            )
        }
        .sheet(isPresented: $showingQuickSavings, onDismiss: refreshSummaryAfterEdit) {
            AddSavingsGoalSheet(viewModel: savingsEditorViewModel, editGoal: nil)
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
                            Task { await fetchSummaryForSelectedDate() }
                        }
                    }
                }
            }
            .presentationDetents([.height(470)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
            .presentationBackground(Color.brandBackground)
        }
    }

    private var quickActionMenu: some View {
        VStack(alignment: .trailing, spacing: 9) {
            if showingQuickActions {
                quickActionButton(
                    title: "Gelir Ekle",
                    icon: "arrow.down.circle.fill",
                    color: .brandSecondary
                ) {
                    closeQuickActions()
                    showingQuickIncome = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))

                quickActionButton(
                    title: "Gider Ekle",
                    icon: "arrow.up.circle.fill",
                    color: .orange
                ) {
                    closeQuickActions()
                    showingQuickExpense = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))

                quickActionButton(
                    title: "Birikim Ekle",
                    icon: "target",
                    color: .brandSecondary
                ) {
                    closeQuickActions()
                    showingQuickSavings = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    showingQuickActions.toggle()
                }
            } label: {
                Image(systemName: showingQuickActions ? "xmark" : "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.brandTextOnAccent)
                    .frame(width: 44, height: 44)
                    .background(Color.brandSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                    .shadow(color: Color.brandSecondary.opacity(0.28), radius: 9, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appLocalized(showingQuickActions ? "Kısayolları kapat" : "Kısayolları aç"))
        }
    }

    private func quickActionButton(
        title: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(color)
                    .frame(width: 20)
                Text(LocalizedStringKey(title))
                    .font(.footnote.bold())
                    .foregroundColor(.brandText)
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
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            showingQuickActions = false
        }
    }

    private func isFirstRunEmpty(_ summary: MonthSummaryResponse) -> Bool {
        summary.earliestRecordDate == nil
            && summary.incomeBreakdown.isEmpty
            && summary.expenseBreakdown.isEmpty
    }

    private var firstRunEmptyState: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Color.brandSecondary.opacity(0.14))
                    .frame(width: 82, height: 82)
                Image(systemName: "chart.pie.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Color.brandSecondary)
            }

            VStack(spacing: 8) {
                Text("Bütçeni oluşturmaya başla")
                    .font(.title3.bold())
                    .foregroundStyle(Color.brandText)
                    .multilineTextAlignment(.center)
                Text("Önce düzenli gelirini ekle, ardından giderlerini planlayarak aylık bakiyeni takip et.")
                    .font(.subheadline)
                    .foregroundStyle(Color.brandText.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 11) {
                Button {
                    showingQuickIncome = true
                } label: {
                    Label("İlk Gelirini Ekle", systemImage: "arrow.down.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.brandTextOnAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.brandSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityHint("Gelir ekleme formunu açar")

                Button {
                    showingQuickExpense = true
                } label: {
                    Label("Gider Ekle", systemImage: "arrow.up.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.brandText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.brandPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .accessibilityHint("Gider ekleme formunu açar")
            }

            Label("Finansal kayıtların yalnızca bu cihazda saklanır.", systemImage: "lock.shield.fill")
                .font(.caption)
                .foregroundStyle(Color.brandText.opacity(0.5))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(Color.brandSecondary.opacity(0.12), lineWidth: 1)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private var emptyMonthState: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.plus")
                .font(.title2)
                .foregroundStyle(Color.brandSecondary)
            Text("Bu ay için kayıt yok")
                .font(.subheadline.bold())
                .foregroundStyle(Color.brandText)
            Text("Yeni bir kayıt ekleyebilir veya başka bir aya geçebilirsin.")
                .font(.caption)
                .foregroundStyle(Color.brandText.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color.brandCard.opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 20)
    }

    // MARK: - Tarih Değiştirici (Oklar ve Başlık)
    private var monthPickerView: some View {
        HStack(spacing: 20) {
            Button(action: { changeMonth(by: -1) }) {
                Image(systemName: "chevron.left")
                    .font(.title3.bold())
                    .foregroundColor(.brandSecondary)
                    .padding(8)
            }
            .disabled(!canGoToPreviousMonth)
            .opacity(canGoToPreviousMonth ? 1 : 0.25)

            Button {
                pickerDate = selectedDate
                showingMonthPicker = true
            } label: {
                HStack(spacing: 6) {
                    Text(cycleTitle(from: selectedDate))
                        .font(.headline)
                    Image(systemName: "calendar")
                        .font(.caption.bold())
                }
                .foregroundColor(.brandText)
                .frame(minWidth: 150)
            }
            .buttonStyle(.plain)

            Button(action: { changeMonth(by: 1) }) {
                Image(systemName: "chevron.right")
                    .font(.title3.bold())
                    .foregroundColor(.brandSecondary)
                    .padding(8)
            }
        }
        .background(Color.brandCard.opacity(0.4))
        .cornerRadius(12)
    }

    // Tarihi biçimlendiren fonksiyon
    private func monthTitle(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "LLLL yyyy"
        formatter.locale = currentAppLocale
        return formatter.string(from: date).capitalized
    }

    private func cycleTitle(from date: Date) -> String {
        guard cycleStartDay > 1,
              let start = cycleStartDate(for: date),
              let nextCycleStart = calendar.date(byAdding: .month, value: 1, to: start),
              let end = calendar.date(byAdding: .day, value: -1, to: nextCycleStart)
        else {
            return monthTitle(from: date)
        }

        let formatter = DateFormatter()
        formatter.locale = currentAppLocale
        formatter.dateFormat = "d MMMM"
        let endFormatter = DateFormatter()
        endFormatter.locale = currentAppLocale
        endFormatter.dateFormat = calendar.component(.year, from: start) == calendar.component(.year, from: end) ? "d MMMM yyyy" : "d MMMM yyyy"
        return "\(formatter.string(from: start).capitalized) - \(endFormatter.string(from: end).capitalized)"
    }

    // Ayı ileri veya geri değiştiren fonksiyon
    private func changeMonth(by value: Int) {
        if let newDate = calendar.date(byAdding: .month, value: value, to: selectedDate),
           value >= 0 || startOfMonth(newDate) >= earliestAllowedMonth {
            selectedDate = newDate
            // Tarih değiştiği an yerel veritabanından yeni özeti oluşturuyoruz.
            Task {
                await fetchSummaryForSelectedDate()
            }
        }
    }

    // Seçili tarihe göre yerel özeti yenileyen ortak fonksiyon.
    private func fetchSummaryForSelectedDate() async {
        let year = calendar.component(.year, from: selectedDate)
        let month = calendar.component(.month, from: selectedDate)
        await viewModel.loadSummary(year: year, month: month, cycleStartDay: cycleStartDay)
    }

    private func refreshSummaryAfterEdit() {
        Task { await fetchSummaryForSelectedDate() }
    }

    private func startOfMonth(_ date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? date
    }

    private func cycleStartDate(for date: Date) -> Date? {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: DateComponents(year: components.year, month: components.month, day: cycleStartDay))
    }

    private var earliestAllowedMonth: Date {
        guard let earliestDate = viewModel.summary?.earliestRecordDate else {
            return startOfMonth(Date())
        }

        let recordMonth = startOfMonth(earliestDate)
        guard cycleStartDay > 1,
              calendar.component(.day, from: earliestDate) < cycleStartDay,
              let previousMonth = calendar.date(byAdding: .month, value: -1, to: recordMonth)
        else {
            return recordMonth
        }
        return previousMonth
    }

    private var canGoToPreviousMonth: Bool {
        startOfMonth(selectedDate) > earliestAllowedMonth
    }

    @ViewBuilder
    private func breakdownSection(title: String, items: [BreakdownItem], positive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStringKey(title))
                .font(.subheadline.bold())
                .foregroundColor(.brandText.opacity(0.7))

            ForEach(Array(items.prefix(3))) { item in
                breakdownRow(
                    item: item,
                    positive: positive,
                    backgroundColor: Color.brandBackground.opacity(0.45)
                )
            }

            if items.count > 3 {
                NavigationLink {
                    allBreakdownItemsView(title: title, items: items, positive: positive)
                } label: {
                    HStack {
                        Text("Daha Fazlası")
                        Spacer()
                        Image(systemName: "chevron.right.circle.fill")
                    }
                    .font(.footnote.bold())
                    .foregroundColor(.brandText)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(Color.brandText.opacity(0.06))
                    .cornerRadius(10)
                }
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .cornerRadius(16)
    }

    private func allBreakdownItemsView(title: String, items: [BreakdownItem], positive: Bool) -> some View {
        ZStack {
            Color.brandBackground.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        breakdownRow(item: item, positive: positive)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(LocalizedStringKey(title))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Kart ve Satır Görünümleri (3 Sütunlu Sade Hali)
    private func balanceCard(summary: MonthSummaryResponse) -> some View {
        let netBalance = summary.remainingBalance
        
        return VStack(spacing: 8) {
            Text("Kalan Bakiye")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.5))
            
            MoneyText(amount: netBalance, fontSize: 40, color: netBalance >= 0 ? .brandSecondary : .red)

            HStack(spacing: 0) {
                Button(action: openIncome) {
                    VStack(spacing: 4) {
                        Text("Gelir").font(.caption).foregroundColor(.brandText.opacity(0.5))
                        MoneyText(amount: summary.totalIncome, fontSize: 15, color: .brandSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                Button(action: openExpense) {
                    VStack(spacing: 4) {
                        Text("Gider").font(.caption).foregroundColor(.brandText.opacity(0.5))
                        MoneyText(amount: summary.totalExpenses, fontSize: 15, color: .red)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)

            VStack(spacing: 4) {
                Text("Birikim").font(.caption).foregroundColor(.brandText.opacity(0.5))
                MoneyText(amount: summary.totalSavings, fontSize: 15, color: .brandSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color.brandCard)
        .cornerRadius(20)
        .padding(.horizontal, 20)
    }

    private func budgetInsightsSection(_ summary: MonthSummaryResponse) -> some View {
        let insights = budgetInsights(for: summary)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.brandSecondary)
                Text("Bütçe Özeti")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        showingBudgetInsights.toggle()
                    }
                    AppFeedback.selection()
                } label: {
                    HStack(spacing: 5) {
                        Text(LocalizedStringKey(showingBudgetInsights ? "Gizle" : "Göster"))
                        Image(systemName: showingBudgetInsights ? "chevron.up" : "chevron.down")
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

            if showingBudgetInsights {
                ForEach(insights) { insight in
                    HStack(spacing: 12) {
                        Image(systemName: insight.icon)
                            .font(.subheadline)
                            .foregroundStyle(insight.color)
                            .frame(width: 28, height: 28)
                            .background(insight.color.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text(insight.text)
                            .font(.caption)
                            .foregroundStyle(Color.brandText.opacity(0.72))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 20)
    }

    private struct BudgetInsight: Identifiable {
        let id = UUID()
        let icon: String
        let text: String
        let color: Color
    }

    private func budgetInsights(for summary: MonthSummaryResponse) -> [BudgetInsight] {
        var result: [BudgetInsight] = []

        if summary.totalIncome > 0 {
            let percentage = Int((summary.totalExpenses / summary.totalIncome * 100).rounded())
            result.append(BudgetInsight(
                icon: "chart.pie.fill",
                text: appLocalized("Gelirinin %%%lld kadarı planlandı.", percentage),
                color: percentage >= 100 ? .red : percentage >= 80 ? .orange : .brandSecondary
            ))
        }

        if let currentIndex = viewModel.monthlyTrends.lastIndex(where: { $0.month <= startOfMonth(selectedDate) }), currentIndex > 0 {
            let previous = viewModel.monthlyTrends[currentIndex - 1]
            if previous.expense > 0 {
                let change = Int(((summary.totalExpenses - previous.expense) / previous.expense * 100).rounded())
                result.append(BudgetInsight(
                    icon: change > 0 ? "arrow.up.right" : "arrow.down.right",
                    text: change == 0
                        ? appLocalized("Giderlerin geçen ayla aynı seviyede.")
                        : appLocalized(change > 0 ? "Giderlerin geçen aya göre %%%lld arttı." : "Giderlerin geçen aya göre %%%lld azaldı.", abs(change)),
                    color: change > 0 ? .orange : .brandSecondary
                ))
            }
        }

        if let largest = summary.expenseBreakdown.max(by: { $0.amount < $1.amount }) {
            result.append(BudgetInsight(
                icon: "arrow.up.circle.fill",
                text: appLocalized("En yüksek giderin %@: %@", ExpenseDisplayName.displayName(largest.name), appMoneyFormatted(largest.amount)),
                color: .orange
            ))
        }

        return result
    }

    private func monthlyPieSection(summary: MonthSummaryResponse) -> some View {
        let incomeLabel = appLocalized("Gelir")
        let expenseLabel = appLocalized("Gider")
        let totalMovement = summary.totalIncome + summary.totalExpenses
        let expenseRatio = totalMovement > 0 ? Int((summary.totalExpenses / totalMovement * 100).rounded()) : 0

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Bu Ay Gelir ve Gider")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                Text(cycleTitle(from: selectedDate))
                    .font(.caption)
                    .foregroundStyle(Color.brandText.opacity(0.45))
            }

            ZStack {
                Chart {
                    if summary.totalIncome > 0 {
                        SectorMark(
                            angle: .value(incomeLabel, summary.totalIncome),
                            innerRadius: .ratio(0.60),
                            angularInset: 2
                        )
                        .cornerRadius(5)
                        .foregroundStyle(Color.brandSecondary)
                    }

                    if summary.totalExpenses > 0 {
                        SectorMark(
                            angle: .value(expenseLabel, summary.totalExpenses),
                            innerRadius: .ratio(0.60),
                            angularInset: 2
                        )
                        .cornerRadius(5)
                        .foregroundStyle(Color.orange)
                    }
                }
                .chartLegend(.hidden)

                VStack(spacing: 1) {
                    Text("%\(expenseRatio)")
                        .font(.title3.bold())
                        .foregroundStyle(Color.orange)
                    Text("Gider Oranı")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.brandText.opacity(0.48))
                }
            }
            .frame(height: 190)
            .accessibilityLabel("Bu ay gelir ve gider pasta grafiği")

            HStack(spacing: 10) {
                monthlyPieValue(title: incomeLabel, amount: summary.totalIncome, color: .brandSecondary)
                monthlyPieValue(title: expenseLabel, amount: summary.totalExpenses, color: .orange)
            }
        }
        .padding(16)
        .background(Color.brandCard)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 20)
    }

    private func monthlyPieValue(title: String, amount: Double, color: Color) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Color.brandText.opacity(0.5))
                MoneyText(amount: amount, fontSize: 14, weight: .semibold, color: .brandText)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity)
        .background(Color.brandBackground.opacity(0.38))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func upcomingPaymentsSection(_ payments: [UpcomingPaymentItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(payments.contains { $0.daysRemaining == 0 } ? .red : .orange)
                Text("Yaklaşan Ödemeler")
                    .font(.subheadline.bold())
                    .foregroundColor(.brandText.opacity(0.85))
                Spacer()
            }

            VStack(spacing: 8) {
                ForEach(payments) { payment in
                    upcomingPaymentRow(payment)
                }
            }
        }
        .padding(14)
        .background(Color.brandCard)
        .cornerRadius(16)
        .padding(.horizontal, 20)
    }

    private func overdueExpensesSection(_ payments: [UpcomingPaymentItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.red)
                Text("Ödenmemiş Giderler")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.brandText)
                Spacer()
                Text("\(payments.count)")
                    .font(.caption.bold())
                    .foregroundStyle(Color.white)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Color.red)
                    .clipShape(Circle())
            }

            VStack(spacing: 8) {
                ForEach(payments) { payment in
                    HStack(spacing: 10) {
                        Image(systemName: "clock.badge.exclamationmark.fill")
                            .font(.subheadline)
                            .foregroundStyle(Color.red)
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ExpenseDisplayName.displayName(payment.name))
                                .font(.subheadline)
                                .foregroundStyle(Color.brandText)
                                .lineLimit(1)
                            Text(appLocalized("%lld gün gecikti", abs(payment.daysRemaining)))
                                .font(.caption2.bold())
                                .foregroundStyle(Color.red.opacity(0.85))
                        }

                        Spacer(minLength: 8)
                        MoneyText(amount: payment.amount, fontSize: 13, weight: .semibold, color: .brandText)
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .background(Color.brandCard)
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.red.opacity(0.20), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 20)
    }

    private func upcomingPaymentRow(_ payment: UpcomingPaymentItem) -> some View {
        let urgent = payment.daysRemaining == 0

        return HStack(spacing: 10) {
            Image(systemName: urgent ? "exclamationmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundColor(urgent ? .red : .orange)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(ExpenseDisplayName.displayName(payment.name))
                    .font(.subheadline)
                    .foregroundColor(.brandText)
                    .lineLimit(1)
                    .layoutPriority(1)

                HStack(spacing: 7) {
                    Text(payment.dueDate.appFormatted())
                        .font(.caption2)
                        .foregroundColor(.brandText.opacity(0.4))

                    Text(upcomingLabel(for: payment.daysRemaining))
                        .font(.caption2.bold())
                        .foregroundColor(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.14))
                        .cornerRadius(7)
                        .fixedSize()
                }
            }

            Spacer(minLength: 8)

            MoneyText(amount: payment.amount, fontSize: 13, weight: .semibold, color: urgent ? .red : .orange)
                .layoutPriority(1)
        }
        .padding(10)
        .background(Color.brandBackground.opacity(0.42))
        .cornerRadius(10)
    }

    private func upcomingLabel(for daysRemaining: Int) -> String {
        switch daysRemaining {
        case 0:
            return appLocalized("Son gün bugün")
        case 1:
            return appLocalized("Son 1 gün")
        case 2:
            return appLocalized("Son 2 gün")
        default:
            return appLocalized("Son 3 gün")
        }
    }

    @ViewBuilder
    private func breakdownRow(
        item: BreakdownItem,
        positive: Bool,
        backgroundColor: Color = .brandCard
    ) -> some View {
        let displayName = positive ? item.name : ExpenseDisplayName.displayName(item.name)

        let rowContent = HStack {
            Text(displayName)
                .foregroundColor(.brandText)
            Spacer()
            MoneyText(amount: item.amount, fontSize: 15, weight: .semibold, color: positive ? .brandSecondary : .red)
        }

        if item.recordID != nil {
            Button {
                openEditor(for: item, positive: positive)
            } label: {
                rowContent
                    .padding(14)
                    .background(backgroundColor)
                    .cornerRadius(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            rowContent
                .padding(14)
                .background(backgroundColor)
                .cornerRadius(12)
        }
    }

    private func openEditor(for item: BreakdownItem, positive: Bool) {
        guard let recordID = item.recordID else { return }

        if positive {
            selectedIncome = IncomeResponse(
                id: recordID,
                name: item.name,
                amount: item.amount,
                category: item.category,
                expectedDate: item.expectedDate,
                startDate: item.startDate,
                endDate: item.endDate
            )
            return
        }

        switch item.category {
        case "fixed_payment":
            let isBill = ExpenseDisplayName.isBill(item.name)
            selectedExpense = SelectedEditItem(
                id: recordID,
                category: isBill ? .bill : .fixed,
                name: ExpenseDisplayName.displayName(item.name),
                amount: item.amount,
                startDate: item.startDate,
                endDate: item.endDate,
                dueDate: item.dueDate
            )
        case "installment":
            selectedExpense = SelectedEditItem(
                id: recordID,
                category: .installment,
                name: item.name,
                amount: item.amount,
                totalAmount: item.totalAmount,
                installmentCount: item.installmentCount,
                startMonth: item.startMonth,
                interestRate: item.interestRate,
                dueDate: item.dueDate
            )
        case "loan_payment":
            selectedExpense = SelectedEditItem(
                id: recordID,
                category: .loan,
                name: item.name,
                amount: item.amount,
                totalAmount: item.totalAmount,
                installmentCount: item.installmentCount,
                startMonth: item.startMonth,
                interestRate: item.interestRate,
                dueDate: item.dueDate
            )
        case "one_time_payment":
            selectedExpense = SelectedEditItem(
                id: recordID,
                category: .oneTime,
                name: item.name,
                amount: item.amount,
                date: item.date,
                dueDate: item.dueDate
            )
        case "exception":
            selectedExpense = SelectedEditItem(
                id: recordID,
                category: .exception,
                name: item.name,
                amount: item.amount,
                startDate: item.startDate,
                endDate: item.endDate,
                dueDate: item.dueDate
            )
        case "savings_goal":
            selectedSavingsGoal = SavingsGoalResponse(
                id: recordID,
                name: item.name,
                monthlyTarget: item.amount,
                totalTarget: item.totalTarget,
                progress: item.progress ?? 1
            )
        default:
            break
        }
    }

    private func incomeCategoryTitle(for category: String) -> String {
        switch category {
        case "salary":
            return appLocalized("Maaş")
        case "extra", "extra_regular":
            return appLocalized("Düzenli Ek Gelir")
        case "receivable":
            return appLocalized("Alacaklar")
        case "other", "extra_irregular":
            return appLocalized("Diğer Gelirler")
        default:
            return appLocalized("Gelir")
        }
    }
}

// MARK: - Preview System
struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
}
