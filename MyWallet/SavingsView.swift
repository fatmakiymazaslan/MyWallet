import SwiftUI

struct SavingsView: View {
    @StateObject private var viewModel = SavingsViewModel()
    @State private var showingAddSheet = false
    
    // Düzenlenmek üzere seçilen hedefi tutacak state
    @State private var selectedGoal: SavingsGoalResponse?

    var body: some View {
        ZStack {
            PremiumBackground()

            if viewModel.isLoading {
                ProgressView().tint(.brandText)
            } else {
                ScrollView {
                    VStack(spacing: 20) {
                        summaryCard

                        if let error = viewModel.errorMessage {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red.opacity(0.9))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if viewModel.goals.isEmpty {
                            emptyState
                        } else {
                            VStack(spacing: 12) {
                                ForEach(viewModel.goals) { goal in
                                    goalRow(goal: goal) {
                                        selectedGoal = goal
                                    }
                                }
                            }
                        }

                        Button(action: { showingAddSheet = true }) {
                            HStack {
                                Image(systemName: "plus")
                                Text("Hedef Ekle")
                            }
                            .font(.footnote.bold())
                            .foregroundColor(.brandSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.brandSecondary.opacity(0.12))
                            .cornerRadius(12)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .task { await viewModel.loadGoals() }
        .sheet(isPresented: $showingAddSheet) {
            AddSavingsGoalSheet(viewModel: viewModel, editGoal: nil)
        }
        .sheet(item: $selectedGoal) { goal in
            AddSavingsGoalSheet(viewModel: viewModel, editGoal: goal)
        }
    }

    private var summaryCard: some View {
        VStack(spacing: 8) {
            Text("Aylık Birikim Hedefi")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.5))
            
            MoneyText(amount: viewModel.totalMonthlyTarget, fontSize: 32, color: .brandSecondary)
            Text("\(viewModel.goals.count) hedef")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.4))
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color.brandCard)
        .cornerRadius(20)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "target")
                .font(.system(size: 40))
                .foregroundColor(.brandText.opacity(0.2))
            Text("Henüz birikim hedefi yok")
                .font(.subheadline)
                .foregroundColor(.brandText.opacity(0.5))
            Text("Tatil, acil durum fonu veya büyük alışverişler için hedef belirle.")
                .font(.caption)
                .foregroundColor(.brandText.opacity(0.35))
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 32)
    }

    // 👈 Tamamen güncellenen, dolum çubuklu akıllı satır tasarımı
    private func goalRow(goal: SavingsGoalResponse, onTap: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name)
                        .font(.subheadline).bold()
                        .foregroundColor(.brandText)
                    if let totalTarget = goal.totalTarget {
                        HStack(spacing: 3) {
                            Text("Toplam hedef:")
                                .font(.caption2)
                                .foregroundColor(.brandText.opacity(0.4))
                            MoneyText(amount: totalTarget, fontSize: 11, weight: .semibold, color: .brandText.opacity(0.4))
                        }
                    }
                }
                Spacer()
                MoneyText(
                    amount: goal.monthlyTarget,
                    fontSize: 15,
                    color: goal.isSkippedThisMonth ? Color.brandText.opacity(0.35) : .brandSecondary
                )
            }

            Button {
                Task { await viewModel.toggleSkipThisMonth(goal: goal) }
            } label: {
                HStack {
                    Image(systemName: goal.isSkippedThisMonth ? "arrow.uturn.backward.circle.fill" : "pause.circle.fill")
                    Text(LocalizedStringKey(goal.isSkippedThisMonth ? "Bu ay dahil et" : "Bu ay birikime para ayırma"))
                }
                .font(.caption.bold())
                .foregroundColor(goal.isSkippedThisMonth ? .brandSecondary : .orange)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background((goal.isSkippedThisMonth ? Color.brandSecondary : Color.orange).opacity(0.12))
                .cornerRadius(10)
            }
            .buttonStyle(.plain)
            
            // Eğer toplam hedef belirtilmişse dolum barını ve yüzde kaç dolduğunu gösteriyoruz
            if let totalTarget = goal.totalTarget, totalTarget > 0 {
                VStack(spacing: 4) {
                    ProgressView(value: goal.progress)
                        .tint(.brandSecondary) // Dolan kısmın turuncu/yeşil marka rengi
                        .background(Color.brandText.opacity(0.1)) // Boş arka plan rengi
                        .scaleEffect(x: 1, y: 1.5, anchor: .center) // Barı hafifçe kalınlaştırdık
                        .cornerRadius(4)
                    
                    HStack {
                        Spacer()
                        Text("%\(Int(goal.progress * 100)) doldu")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.brandSecondary)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .background(Color.brandCard)
        .cornerRadius(12)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
        .contextMenu {
            Button(role: .destructive) {
                Task { await viewModel.deleteGoal(id: goal.id) }
            } label: {
                Label("Sil", systemImage: "trash")
            }
        }
    }
}

struct AddSavingsGoalSheet: View {
    @ObservedObject var viewModel: SavingsViewModel
    @Environment(\.dismiss) private var dismiss
    
    let editGoal: SavingsGoalResponse?

    @State private var name = ""
    @State private var monthlyTarget = ""
    @State private var totalTarget = ""
    @State private var includeTotalTarget = false

    var body: some View {
        NavigationStack {
            ZStack {
                PremiumBackground()
                VStack(spacing: 16) {
                    TextField("", text: $name, prompt: Text("Hedef adı (örn: Tatil)").foregroundColor(.brandText.opacity(0.55)))
                        .padding(14)
                        .background(Color.brandCard)
                        .cornerRadius(12)
                        .foregroundColor(.brandText)

                    AmountTextField(placeholder: "Aylık hedef tutar", text: $monthlyTarget)

                    Toggle("Toplam hedef belirle", isOn: $includeTotalTarget)
                        .foregroundColor(.brandText)

                    if includeTotalTarget {
                        AmountTextField(placeholder: "Toplam hedef tutar", text: $totalTarget)
                    }

                    saveButton

                    if editGoal != nil {
                        deleteButton
                    }

                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle(appLocalized(editGoal == nil ? "Birikim Hedefi" : "Hedefi Düzenle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("İptal") { dismiss() }
                }
            }
            .onAppear {
                if let editGoal {
                    name = editGoal.name
                    monthlyTarget = decimalInputFormat(editGoal.monthlyTarget)
                    
                    if let total = editGoal.totalTarget {
                        totalTarget = decimalInputFormat(total)
                        includeTotalTarget = true
                    }
                }
            }
        }
    }

    private var saveButton: some View {
        Button(action: {
            Task {
                guard let monthlyValue = AmountParser.parse(monthlyTarget) else { return }
                let totalValue: Double? = {
                    guard includeTotalTarget else { return nil }
                    return AmountParser.parse(totalTarget)
                }()
                
                let success: Bool
                if let editGoal {
                    success = await viewModel.updateGoal(id: editGoal.id, name: name, monthlyTarget: monthlyValue, totalTarget: totalValue)
                } else {
                    success = await viewModel.addGoal(name: name, monthlyTarget: monthlyValue, totalTarget: totalValue)
                }
                if success {
                    AppFeedback.success()
                    dismiss()
                }
            }
        }) {
            Text(appLocalized(editGoal == nil ? "Kaydet" : "Değişiklikleri Kaydet"))
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.brandPrimary)
                .cornerRadius(14)
        }
        .disabled(!isFormValid)
    }

    private var deleteButton: some View {
        Button(action: {
            Task {
                if let editGoal {
                    await viewModel.deleteGoal(id: editGoal.id)
                    dismiss()
                }
            }
        }) {
            Text("Hedefi Sil")
                .bold()
                .foregroundColor(.brandText)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.red.opacity(0.8))
                .cornerRadius(14)
        }
    }

    private var isFormValid: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        guard AmountParser.isValidPositive(monthlyTarget) else { return false }
        if includeTotalTarget {
            guard AmountParser.isValidPositive(totalTarget) else { return false }
        }
        return true
    }

    private func decimalInputFormat(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = currentAppLocale
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

// MARK: - Preview System
struct SavingsView_Previews: PreviewProvider {
    static var previews: some View {
        SavingsView()
    }
}
