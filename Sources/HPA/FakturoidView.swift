import SwiftUI
import AppKit

struct FakturoidView: View {
    @ObservedObject private var store = ListyStore.shared
    @AppStorage("listyTargetHours") private var targetHours: Double = 129
    @AppStorage("fakturoidAmount") private var amount: Double = FakturoidConfig.defaultAmount
    // Optional flat fee added on top of `amount` (not a separate invoice line —
    // gets folded into the single line's unit_price). Persists across runs so
    // the typical recurring paušál survives app restarts; user can zero it
    // out anytime via the "Vynulovat" button.
    @AppStorage("fakturoidPausal") private var pausal: Double = 0
    // One-off extra work (vícepráce) billed as its own invoice line. Deliberately not persisted
    // (unlike paušál) so it never sneaks onto next month's invoice.
    @State private var bonus: Double = 0
    // What the extra work was; printed in its invoice line.
    @State private var bonusDescription = ""
    @State private var year: Int
    @State private var month: Int
    @State private var invoice: FakturoidClient.Invoice?
    @State private var busy = false
    @State private var log: [String] = []

    // Total that actually gets sent to Fakturoid / shown in the confirm dialog.
    private var totalAmount: Double { amount - feeCut + pausal + bonus }

    // Listy month for the selected period, once its DL is filled in.
    private var dlMonth: MonthEntry? {
        store.data.months.first { $0.year == year && $0.month == month && !$0.dl.rows.isEmpty }
    }

    private var missingHours: Double {
        dlMonth.map { FeeCut.missingHours(for: $0, targetHours: targetHours) } ?? 0
    }

    // CZK the missing hours are worth, whether or not the reduction is on.
    private var possibleCut: Double {
        FeeCut.amount(missing: missingHours, baseAmount: amount, targetHours: targetHours)
    }

    // CZK actually taken off (switched on here or in the DL form).
    private var feeCut: Double { dlMonth?.feeCut == true ? possibleCut : 0 }

    init() {
        // Default to the previous month (the period you'd normally invoice).
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month], from: Date())
        var y = c.year ?? 2026, m = c.month ?? 1
        if m == 1 { m = 12; y -= 1 } else { m -= 1 }
        // One-time: a stored amount equal to an earlier default moves to the
        // current one (the field persists whatever was last shown).
        let d = UserDefaults.standard
        if !d.bool(forKey: "fakturoidAmount92720") {
            if let stored = d.object(forKey: "fakturoidAmount") as? Double,
               FakturoidConfig.supersededAmounts.contains(stored) {
                d.removeObject(forKey: "fakturoidAmount")
            }
            d.set(true, forKey: "fakturoidAmount92720")
        }
        _year = State(initialValue: y)
        _month = State(initialValue: m)
    }

    private var periodLabel: String { "\(CzCal.monthName(month)) \(year)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(minWidth: 560, minHeight: 520)
        // Re-evaluate which invoice exists whenever the period changes.
        .onChange(of: year) { _ in invoice = nil }
        .onChange(of: month) { _ in invoice = nil }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fakturace → Fakturoid").font(.title2).bold()
            Text("Měsíční faktura pro \(FakturoidConfig.clientName). Vystaví se na poslední den "
                 + "vybraného období; pokud už pro období existuje, jen se načte.")
                .font(.callout).foregroundStyle(.secondary)

            HStack {
                Text("Období").frame(width: 90, alignment: .leading)
                Picker("", selection: $month) {
                    ForEach(1...12, id: \.self) { m in Text(CzCal.monthName(m)).tag(m) }
                }.labelsHidden().frame(width: 130)
                Picker("", selection: $year) {
                    ForEach(2025...2028, id: \.self) { y in Text(String(y)).tag(y) }
                }.labelsHidden().frame(width: 90)
            }
            HStack {
                Text("Částka").frame(width: 90, alignment: .leading)
                TextField("", value: $amount, format: .number)
                    .textFieldStyle(.roundedBorder).frame(width: 100)
                    .multilineTextAlignment(.trailing)
                Text("CZK").foregroundStyle(.secondary)
            }
            if missingHours > 0, let m = dlMonth {
                HStack {
                    Text("Krácení").frame(width: 90, alignment: .leading)
                    if m.feeCut == true {
                        Text("−\(formatHours(feeCut))").foregroundStyle(.red)
                        Text("CZK (v DL chybí \(formatHours(missingHours)) h)").foregroundStyle(.secondary)
                        Button("Zrušit krácení") { store.setFeeCut(false, forMonth: m.id) }
                            .buttonStyle(.borderless).controlSize(.small)
                    } else {
                        Button("Pokrátit podle DL o \(formatHours(missingHours)) h (−\(formatHours(possibleCut)) Kč)") {
                            store.setFeeCut(true, forMonth: m.id)
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
            HStack {
                Text("Paušál").frame(width: 90, alignment: .leading)
                TextField("0", value: $pausal, format: .number)
                    .textFieldStyle(.roundedBorder).frame(width: 100)
                    .multilineTextAlignment(.trailing)
                Text("CZK").foregroundStyle(.secondary)
                Button("Claude max (2670)") { pausal = 2670 }
                    .buttonStyle(.bordered).controlSize(.small)
                Button("Claude pro (530)") { pausal = 530 }
                    .buttonStyle(.bordered).controlSize(.small)
                if pausal != 0 {
                    Button("Vynulovat") { pausal = 0 }
                        .buttonStyle(.borderless).controlSize(.small)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Vícepráce").frame(width: 90, alignment: .leading)
                    TextField("0", value: $bonus, format: .number)
                        .textFieldStyle(.roundedBorder).frame(width: 100)
                        .multilineTextAlignment(.trailing)
                    Text("CZK").foregroundStyle(.secondary)
                    Button("\(formatHours(FakturoidConfig.defaultBonus)) Kč") {
                        bonus = FakturoidConfig.defaultBonus
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    if bonus != 0 {
                        Button("Vynulovat") { bonus = 0; bonusDescription = "" }
                            .buttonStyle(.borderless).controlSize(.small)
                    }
                }
                if bonus != 0 {
                    HStack(alignment: .top) {
                        Text("Co to bylo").frame(width: 90, alignment: .leading)
                        TextField("např. migrace dat, školení uživatelů", text: $bonusDescription, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(1...4)
                    }
                }
            }
            HStack {
                Text("Celkem").frame(width: 90, alignment: .leading)
                Text(formatHours(totalAmount)).bold()
                Text("CZK").foregroundStyle(.secondary)
                if hasAdjustments {
                    Text("(\(breakdown))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Vystaveno").frame(width: 90, alignment: .leading)
                Text(FakturoidClient.lastDay(year: year, month: month)
                     + "  ·  splatnost \(FakturoidConfig.dueDays) dní").foregroundStyle(.secondary)
            }

            if !FakturoidClient.hasCreds {
                Label("Chybí Fakturoid přihlášení — vlož client ID/secret v Settings.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
            }
        }
        .padding(16)
    }

    private var hasAdjustments: Bool { feeCut != 0 || pausal != 0 || bonus != 0 }

    // "92720 − krácení 6469 + paušál 2670 + vícepráce 30000" — shown next to the
    // total and in the confirm dialog whenever the base amount is adjusted.
    private var breakdown: String {
        let base = formatHours(amount)
        var parts = [feeCut != 0 ? "\(base) − krácení \(formatHours(feeCut))" : base]
        if pausal != 0 { parts.append("paušál \(formatHours(pausal))") }
        if bonus != 0 { parts.append("vícepráce \(formatHours(bonus))") }
        return parts.joined(separator: " + ")
    }

    private func lineBox(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private func checkLabel(_ result: InvoiceCheck.Result) -> some View {
        switch result {
        case .ok(let text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .mismatch(let text):
            Label(text, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(bonus != 0 ? "Text položek" : "Text položky")
                .font(.caption).foregroundStyle(.secondary)
            lineBox(FakturoidConfig.lineText(month: month, year: year, pausal: pausal))
            if bonus != 0 {
                lineBox("\(FakturoidConfig.bonusLine(bonusDescription)) — \(formatHours(bonus)) CZK")
            }

            if let inv = invoice {
                HStack(spacing: 12) {
                    Label("Faktura \(inv.number) — \(inv.status)", systemImage: "doc.text.fill")
                        .foregroundStyle(.green)
                    if let url = URL(string: inv.htmlURL) {
                        Link(destination: url) {
                            Label("Otevřít ve Fakturoidu", systemImage: "arrow.up.right.square")
                        }
                        .font(.callout)
                    }
                }
                checkLabel(InvoiceCheck.compare(inv, month: dlMonth, baseAmount: amount,
                                                targetHours: targetHours))
            }

            if !log.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(log, id: \.self) { Text($0).font(.caption.monospaced()) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                .frame(height: 100).background(Color(nsColor: .textBackgroundColor))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footer: some View {
        HStack {
            Text("Klient: ").foregroundColor(.secondary)
                + Text("SŠ gastronomická a hotelová").bold()
            Spacer()
            if busy { ProgressView().controlSize(.small).padding(.trailing, 6) }
            Button { Task { await findOrCreate() } } label: {
                Label("Najít / vytvořit fakturu", systemImage: "doc.badge.plus")
            }
            .controlSize(.large)
            .disabled(busy || !FakturoidClient.hasCreds)

            Button { Task { await download() } } label: {
                Label("Stáhnout PDF", systemImage: "arrow.down.doc")
            }
            .controlSize(.large)
            .disabled(busy || invoice == nil)

            Button { Task { await emailFakturaDL() } } label: {
                Label("Poslat fakturu + DL", systemImage: "envelope")
            }
            .controlSize(.large).keyboardShortcut(.defaultAction)
            .disabled(busy || invoice == nil)
        }
        .padding(16)
    }

    @MainActor
    private func emailFakturaDL() async {
        busy = true; defer { busy = false }
        log.append("• Připravuji e-mail (faktura + DL) pro \(periodLabel)…")
        do {
            let opened = try await InvoiceMail.composeFakturaAndDL(year: year, month: month)
            log.append(opened ? "✓ Otevřen draft v Mailu." : "Zrušeno.")
        } catch {
            log.append("✗ \(error.localizedDescription)")
            InvoiceMail.alert(error)
        }
    }

    @MainActor
    private func findOrCreate() async {
        busy = true; defer { busy = false }
        log = ["• Hledám fakturu pro \(periodLabel)…"]
        do {
            if let found = try await FakturoidClient.findInvoice(year: year, month: month) {
                invoice = found
                log.append("✓ Nalezena \(found.number) (\(found.status)) — nevytvářím novou.")
                if feeCut != 0 {
                    log.append("! Krácení se do existující faktury nepropíše — uprav ji ve Fakturoidu.")
                }
                return
            }
            log.append("• Pro \(periodLabel) faktura neexistuje.")
            let adjustmentNote = hasAdjustments ? " (\(breakdown))" : ""
            let cutWarning = missingHours > 0 && feeCut == 0
                ? "\n\nPozor: v DL chybí \(formatHours(missingHours)) h a částka není pokrácená." : ""
            let ok = confirmCreate(
                title: "Vytvořit fakturu?",
                text: "Pro \(periodLabel) vytvořit fakturu pro \(FakturoidConfig.clientName) "
                    + "na \(formatHours(totalAmount)) CZK\(adjustmentNote) "
                    + "(vystaveno \(FakturoidClient.lastDay(year: year, month: month)))?\(cutWarning)")
            guard ok else { log.append("Zrušeno."); return }
            let created = try await FakturoidClient.createInvoice(year: year, month: month, amount: amount - feeCut + pausal, pausal: pausal, bonus: bonus, bonusDescription: bonusDescription)
            invoice = created
            log.append("✓ Vytvořena \(created.number) (\(created.status)).")
            NotificationManager.shared.post(title: "HPA — Fakturoid",
                body: "Vytvořena faktura \(created.number) pro \(periodLabel).", kind: .success)
        } catch {
            log.append("✗ \(error.localizedDescription)")
            NotificationManager.shared.post(title: "HPA — Fakturoid",
                body: "Chyba: \(error.localizedDescription)", kind: .failure)
        }
    }

    @MainActor
    private func download() async {
        guard let inv = invoice else { return }
        busy = true; defer { busy = false }
        log.append("• Stahuji PDF \(inv.number)…")
        do {
            let url = try await FakturoidClient.downloadPDF(inv)
            log.append("✓ Uloženo: \(url.path)")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            log.append("✗ \(error.localizedDescription)")
        }
    }
}
