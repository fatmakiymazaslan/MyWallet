import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct WalletBackup: Codable {
    let version: Int
    let createdAt: Date
    let records: [WalletBackupRecord]
    let cycleStartDay: Int
    let localStates: [String: [String]]
}

struct WalletBackupRecord: Codable {
    let id: UUID
    let kind: String
    let payload: Data
    let createdAt: Date
}

struct WalletExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .pdf] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
enum WalletDataTransfer {
    static func backupDocument() throws -> WalletExportDocument {
        let backup = try WalletBackup(
            version: 1,
            createdAt: Date(),
            records: WalletStore.shared.backupRecords(),
            cycleStartDay: max(1, UserDefaults.standard.integer(forKey: "cycleStartDay")),
            localStates: localRecordStates()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return WalletExportDocument(data: try encoder.encode(backup))
    }

    static func restore(from data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(WalletBackup.self, from: data)
        guard backup.version == 1 else { throw TransferError.unsupportedBackup }
        try WalletStore.shared.restore(records: backup.records)

        clearLocalRecordStates()
        UserDefaults.standard.set(min(max(backup.cycleStartDay, 1), 28), forKey: "cycleStartDay")
        for (key, values) in backup.localStates {
            UserDefaults.standard.set(values, forKey: key)
        }
        NotificationCenter.default.post(name: .walletDataChanged, object: nil)
    }

    static func csvDocument(mode: AppAccountMode = .personal) throws -> WalletExportDocument {
        let rows = try exportRows(mode: mode)
        var lines = ["Tür,Tarih,Ad,Tutar,Detay"]
        lines += rows.map { row in
            [row.type, row.date, row.name, String(format: "%.2f", row.amount), row.detail]
                .map(csvEscaped)
                .joined(separator: ",")
        }
        let text = "\u{FEFF}" + lines.joined(separator: "\n")
        return WalletExportDocument(data: Data(text.utf8))
    }

    static func pdfDocument(mode: AppAccountMode = .personal) throws -> WalletExportDocument {
        let rows = try exportRows(mode: mode)
        let reportTitle = mode == .business
            ? appLocalized("MyWallet Ticari Hesap Raporu")
            : appLocalized("MyWallet Finansal Rapor")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let data = renderer.pdfData { context in
            var y: CGFloat = 42

            func beginPage() {
                context.beginPage()
                y = 42
                draw(reportTitle, at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 20), color: .black)
                y += 30
                draw(Date().appFormatted(), at: CGPoint(x: 36, y: y), font: .systemFont(ofSize: 10), color: .darkGray)
                y += 28
            }

            beginPage()
            if rows.isEmpty {
                draw(appLocalized("Dışa aktarılacak kayıt yok."), at: CGPoint(x: 36, y: y), font: .systemFont(ofSize: 13), color: .darkGray)
            } else {
                for row in rows {
                    if y > 790 { beginPage() }
                    draw(row.type, at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 10), color: .black)
                    draw(row.name, at: CGPoint(x: 125, y: y), font: .systemFont(ofSize: 10), color: .black, width: 245)
                    draw(appMoneyFormatted(row.amount), at: CGPoint(x: 390, y: y), font: .boldSystemFont(ofSize: 10), color: .black, width: 165, alignment: .right)
                    y += 15
                    draw(row.date + (row.detail.isEmpty ? "" : " • \(row.detail)"), at: CGPoint(x: 125, y: y), font: .systemFont(ofSize: 8), color: .gray, width: 430)
                    y += 18
                    UIColor(white: 0.88, alpha: 1).setStroke()
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: 36, y: y))
                    path.addLine(to: CGPoint(x: 559, y: y))
                    path.stroke()
                    y += 9
                }
            }
        }
        return WalletExportDocument(data: data)
    }

    static func customerCSVDocument(customer: CustomerRecord) throws -> WalletExportDocument {
        let rows = try customerExportRows(for: customer)
        var lines = ["Tür,Tarih,Tutar,Kalan,Ödeme Yöntemi,Durum,Not"]
        lines += rows.map { row in
            [
                row.type,
                row.date.appFormatted(),
                String(format: "%.2f", row.amount),
                row.remainingAmount.map { String(format: "%.2f", $0) } ?? "",
                row.paymentMethod?.title ?? "",
                row.status,
                row.note ?? ""
            ]
            .map(csvEscaped)
            .joined(separator: ",")
        }
        let text = "\u{FEFF}" + lines.joined(separator: "\n")
        return WalletExportDocument(data: Data(text.utf8))
    }

    static func customerPDFDocument(customer: CustomerRecord) throws -> WalletExportDocument {
        let rows = try customerExportRows(for: customer)
        let totalReceivable = rows
            .filter { $0.type == "Alacak" }
            .reduce(0) { $0 + ($1.remainingAmount ?? 0) }
        let totalPayable = rows
            .filter { $0.type == "Borç" }
            .reduce(0) { $0 + ($1.remainingAmount ?? 0) }
        let net = totalReceivable - totalPayable
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let data = renderer.pdfData { context in
            var y: CGFloat = 38

            func beginPage(showSummary: Bool) {
                context.beginPage()
                y = 38
                draw("MyWallet Ticari Hesap Ekstresi", at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 19), color: .black)
                y += 28
                draw(customer.name, at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 15), color: .black)
                y += 21
                if let phone = customer.phoneNumber, !phone.isEmpty {
                    draw(phone, at: CGPoint(x: 36, y: y), font: .systemFont(ofSize: 10), color: .darkGray)
                    y += 17
                }
                draw("Rapor tarihi: \(Date().appFormatted())", at: CGPoint(x: 36, y: y), font: .systemFont(ofSize: 9), color: .gray)
                y += 24
                if showSummary {
                    draw("Açık alacak: \(appMoneyFormatted(totalReceivable))", at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 10), color: .systemGreen, width: 170)
                    draw("Açık borç: \(appMoneyFormatted(totalPayable))", at: CGPoint(x: 210, y: y), font: .boldSystemFont(ofSize: 10), color: .systemRed, width: 170)
                    draw("Net: \(appMoneyFormatted(abs(net)))", at: CGPoint(x: 384, y: y), font: .boldSystemFont(ofSize: 10), color: .black, width: 175, alignment: .right)
                    y += 29
                }
                UIColor(white: 0.78, alpha: 1).setStroke()
                let headerLine = UIBezierPath()
                headerLine.move(to: CGPoint(x: 36, y: y))
                headerLine.addLine(to: CGPoint(x: 559, y: y))
                headerLine.stroke()
                y += 12
            }

            beginPage(showSummary: true)
            if rows.isEmpty {
                draw("Bu kişiye ait hesap hareketi bulunmuyor.", at: CGPoint(x: 36, y: y), font: .systemFont(ofSize: 12), color: .darkGray)
            } else {
                for row in rows {
                    if y > 785 { beginPage(showSummary: false) }
                    let color: UIColor = (row.type == "Alacak" || row.type == "Tahsilat") ? .systemGreen : .systemRed
                    draw(row.type, at: CGPoint(x: 36, y: y), font: .boldSystemFont(ofSize: 10), color: color, width: 90)
                    draw(row.date.appFormatted(), at: CGPoint(x: 126, y: y), font: .systemFont(ofSize: 9), color: .darkGray, width: 110)
                    draw(appMoneyFormatted(row.amount), at: CGPoint(x: 390, y: y), font: .boldSystemFont(ofSize: 10), color: .black, width: 169, alignment: .right)
                    y += 15
                    var details = [String]()
                    if let method = row.paymentMethod { details.append(method.title) }
                    if !row.status.isEmpty { details.append(row.status) }
                    if let remaining = row.remainingAmount, remaining > 0.005 { details.append("Kalan: \(appMoneyFormatted(remaining))") }
                    if let note = row.note, !note.isEmpty { details.append(note) }
                    draw(details.joined(separator: " • "), at: CGPoint(x: 126, y: y), font: .systemFont(ofSize: 8), color: .gray, width: 433)
                    y += 17
                    UIColor(white: 0.9, alpha: 1).setStroke()
                    let line = UIBezierPath()
                    line.move(to: CGPoint(x: 36, y: y))
                    line.addLine(to: CGPoint(x: 559, y: y))
                    line.stroke()
                    y += 9
                }
            }
        }
        return WalletExportDocument(data: data)
    }

    private struct CustomerExportRow {
        let type: String
        let date: Date
        let amount: Double
        let remainingAmount: Double?
        let paymentMethod: CariPaymentMethod?
        let status: String
        let note: String?
    }

    private static func customerExportRows(for customer: CustomerRecord) throws -> [CustomerExportRow] {
        let store = WalletStore.shared
        func matches(id: UUID?, name: String) -> Bool {
            if let id { return id == customer.id }
            return name.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(customer.name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        }
        var rows = [CustomerExportRow]()
        rows += try store.receivables().filter { matches(id: $0.customerID, name: $0.counterpartyName) }.map {
            CustomerExportRow(type: "Alacak", date: $0.date, amount: $0.amount, remainingAmount: $0.remainingAmount, paymentMethod: $0.paymentMethod, status: $0.isSettled ? "Tahsil edildi" : "Açık", note: $0.note)
        }
        rows += try store.payables().filter { matches(id: $0.customerID, name: $0.counterpartyName) }.map {
            CustomerExportRow(type: "Borç", date: $0.date, amount: $0.amount, remainingAmount: $0.remainingAmount, paymentMethod: $0.paymentMethod, status: $0.isSettled ? "Ödendi" : "Açık", note: $0.note)
        }
        rows += try store.receivableCollections().filter { matches(id: $0.customerID, name: $0.counterpartyName) }.map {
            CustomerExportRow(type: "Tahsilat", date: $0.date, amount: $0.amount, remainingAmount: nil, paymentMethod: $0.paymentMethod, status: "Tamamlandı", note: $0.note)
        }
        rows += try store.payablePayments().filter { matches(id: $0.customerID, name: $0.counterpartyName) }.map {
            CustomerExportRow(type: "Ödeme", date: $0.date, amount: $0.amount, remainingAmount: nil, paymentMethod: $0.paymentMethod, status: "Tamamlandı", note: $0.note)
        }
        return rows.sorted { $0.date < $1.date }
    }

    private struct ExportRow {
        let type: String
        let date: String
        let name: String
        let amount: Double
        let detail: String
    }

    private static func exportRows(mode: AppAccountMode) throws -> [ExportRow] {
        let store = WalletStore.shared
        var rows: [ExportRow] = []

        if mode == .business {
            rows += try store.receivables().map { item in
                ExportRow(
                    type: appLocalized("Alacak"),
                    date: item.date.appFormatted(),
                    name: item.counterpartyName,
                    amount: item.amount,
                    detail: cariDetail(
                        remainingAmount: item.remainingAmount,
                        paymentMethod: item.paymentMethod,
                        status: item.isSettled ? appLocalized("Tahsil edildi") : appLocalized("Açık"),
                        dueDate: item.dueDate,
                        note: item.note
                    )
                )
            }
            rows += try store.payables().map { item in
                ExportRow(
                    type: appLocalized("Borç"),
                    date: item.date.appFormatted(),
                    name: item.counterpartyName,
                    amount: item.amount,
                    detail: cariDetail(
                        remainingAmount: item.remainingAmount,
                        paymentMethod: item.paymentMethod,
                        status: item.isSettled ? appLocalized("Ödendi") : appLocalized("Açık"),
                        dueDate: item.dueDate,
                        note: item.note
                    )
                )
            }
            rows += try store.receivableCollections().map { item in
                ExportRow(
                    type: appLocalized("Tahsilat"),
                    date: item.date.appFormatted(),
                    name: item.counterpartyName,
                    amount: item.amount,
                    detail: cariDetail(paymentMethod: item.paymentMethod, status: appLocalized("Tamamlandı"), note: item.note)
                )
            }
            rows += try store.payablePayments().map { item in
                ExportRow(
                    type: appLocalized("Ödeme"),
                    date: item.date.appFormatted(),
                    name: item.counterpartyName,
                    amount: item.amount,
                    detail: cariDetail(paymentMethod: item.paymentMethod, status: appLocalized("Tamamlandı"), note: item.note)
                )
            }
            return rows.sorted { $0.date < $1.date }
        }

        rows += try store.incomes().map { ExportRow(type: appLocalized("Gelir"), date: ($0.expectedDate ?? $0.startDate ?? $0.createdAt ?? Date()).appFormatted(), name: $0.name, amount: $0.amount, detail: incomeCategory($0.category)) }
        rows += try store.fixedPayments().map { ExportRow(type: ExpenseDisplayName.isBill($0.name) ? appLocalized("Faturalar") : appLocalized("Sabit Giderler"), date: $0.startDate.appFormatted(), name: ExpenseDisplayName.displayName($0.name), amount: $0.amount, detail: $0.dueDate.map { appLocalized("Son ödeme: %@", $0.appFormatted()) } ?? "") }
        rows += try store.installments().map { ExportRow(type: appLocalized("Taksitler"), date: $0.startMonth.appFormatted(), name: $0.name, amount: $0.monthlyAmount, detail: appLocalized("%lld/%lld taksit kaldı", $0.remainingInstallments, $0.installmentCount)) }
        rows += try store.loanPayments().map { ExportRow(type: appLocalized("Kredi Ödemeleri"), date: $0.startMonth.appFormatted(), name: $0.name, amount: $0.monthlyAmount, detail: appLocalized("%lld/%lld taksit kaldı", $0.remainingInstallments, $0.installmentCount)) }
        rows += try store.oneTimePayments().map { ExportRow(type: appLocalized("Tek Seferlik"), date: $0.date.appFormatted(), name: $0.name, amount: $0.amount, detail: "") }
        rows += try store.exceptionPayments().map { ExportRow(type: appLocalized("Diğer"), date: $0.startDate.appFormatted(), name: $0.name, amount: $0.amount, detail: $0.endDate.appFormatted()) }
        rows += try store.savingsGoals().map { ExportRow(type: appLocalized("Birikim"), date: ($0.createdAt ?? Date()).appFormatted(), name: $0.name, amount: $0.monthlyTarget, detail: $0.totalTarget.map(appMoneyFormatted) ?? "") }
        return rows.sorted { $0.date < $1.date }
    }

    private static func cariDetail(
        remainingAmount: Double? = nil,
        paymentMethod: CariPaymentMethod? = nil,
        status: String,
        dueDate: Date? = nil,
        note: String? = nil
    ) -> String {
        var details = [status]
        if let remainingAmount {
            details.append(appLocalized("Kalan: %@", appMoneyFormatted(remainingAmount)))
        }
        if let paymentMethod {
            details.append(paymentMethod.title)
        }
        if let dueDate {
            details.append(appLocalized("Vade: %@", dueDate.appFormatted()))
        }
        if let note = note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            details.append(note)
        }
        return details.joined(separator: " • ")
    }

    private static func incomeCategory(_ category: String) -> String {
        switch category {
        case "salary": return appLocalized("Maaş")
        case "extra_regular", "extra": return appLocalized("Düzenli Ek Gelir")
        case "receivable": return appLocalized("Alacaklar")
        default: return appLocalized("Diğer Gelirler")
        }
    }

    private static func localRecordStates() -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: UserDefaults.standard.dictionaryRepresentation().compactMap { key, value in
            guard key.hasPrefix("skippedSavingsGoal") || key.hasPrefix("paidExpenseIDs"), let values = value as? [String] else { return nil }
            return (key, values)
        })
    }

    private static func clearLocalRecordStates() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("skippedSavingsGoal") || key.hasPrefix("paidExpenseIDs") {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private static func csvEscaped(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    nonisolated private static func draw(_ text: String, at point: CGPoint, font: UIFont, color: UIColor, width: CGFloat = 520, alignment: NSTextAlignment = .left) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        (text as NSString).draw(in: CGRect(x: point.x, y: point.y, width: width, height: 28), withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }
}

enum TransferError: LocalizedError {
    case unsupportedBackup

    var errorDescription: String? {
        appLocalized("Bu yedek dosyası sürümü desteklenmiyor.")
    }
}
