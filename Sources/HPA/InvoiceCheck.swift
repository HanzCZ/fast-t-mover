import Foundation

// Does the invoice amount match the hours in the DL?
enum InvoiceCheck {
    enum Result: Equatable {
        case ok(String)
        case mismatch(String)
    }

    // Before September 2026 the fee was 92 000 CZK for 128 h.
    static let legacyAmount: Double = 92000

    static func compare(_ inv: FakturoidClient.Invoice, month: MonthEntry?,
                        baseAmount: Double, targetHours: Double) -> Result {
        guard let month, !month.dl.rows.isEmpty else {
            return .mismatch("DL pro tohle období chybí nebo je prázdný.")
        }
        guard let line = inv.mainLineTotal else {
            return .mismatch("Z faktury \(inv.number) se nepodařilo přečíst částku.")
        }

        // Take off the paušál folded into the line; it's named in the line text.
        var paid = line
        if let r = inv.mainLineName.range(of: " + přefakturace") {
            let suffix = String(inv.mainLineName[r.lowerBound...])
            guard let pausal = FakturoidConfig.knownPausals.first(where: {
                FakturoidConfig.pausalSuffix($0) == suffix
            }) else {
                return .mismatch("Faktura obsahuje paušál v neznámé výši, částku je potřeba ověřit ručně.")
            }
            paid -= pausal
        }

        let legacy = month.ym < ListyTarget.currentFromYM
        let full = legacy ? legacyAmount : baseAmount
        let hours = legacy ? ListyTarget.legacyHours : targetHours
        let missing = FeeCut.missingHours(for: month, targetHours: targetHours)
        let expected = full - FeeCut.amount(missing: missing, baseAmount: full, targetHours: hours)
        let dl = "DL \(formatHours(month.dl.totalHours)) h"

        if abs(paid - expected) <= 1 {   // rounding
            return .ok("\(dl) a faktura sedí (\(formatHours(paid)) Kč).")
        }
        return .mismatch("\(dl) odpovídá \(formatHours(expected)) Kč, na faktuře je \(formatHours(paid)) Kč.")
    }

    // Same check with the amounts from Settings and the stored DL.
    static func compareStored(_ inv: FakturoidClient.Invoice, year: Int, month: Int) -> Result {
        let d = UserDefaults.standard
        return compare(inv,
                       month: ListyStore.shared.data.months.first { $0.year == year && $0.month == month },
                       baseAmount: d.object(forKey: "fakturoidAmount") as? Double ?? FakturoidConfig.defaultAmount,
                       targetHours: d.object(forKey: "listyTargetHours") as? Double ?? 129)
    }
}
