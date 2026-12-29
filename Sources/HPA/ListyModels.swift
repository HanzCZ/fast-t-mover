import Foundation

// Document kind: Objednávkový list (order) vs Dodávkový list (delivery).
enum DocKind: String, Codable, CaseIterable, Hashable {
    case ol
    case dl

    var shortPrefix: String { self == .ol ? "OL" : "DL" }
    var czTitle: String { self == .ol ? "Objednávkový list" : "Dodávkový list" }
    var czShort: String { self == .ol ? "OL" : "DL" }
}

// A single row of a document. The body is an ordered list of rows so we can
// faithfully reproduce the freeform layout: bold section headers, line items
// with hours, standalone bold items, and blank separator rows.
enum RowKind: String, Codable, Hashable {
    case section   // bold header spanning the row, no hours
    case item      // description + hours
    case spacer    // blank separator
}

struct DocRow: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: RowKind
    var text: String = ""
    var hours: Double? = nil
    var bold: Bool = false

    static func section(_ t: String) -> DocRow { DocRow(kind: .section, text: t, bold: true) }
    static func item(_ t: String, _ h: Double, bold: Bool = false) -> DocRow {
        DocRow(kind: .item, text: t, hours: h, bold: bold)
    }
    static func spacer() -> DocRow { DocRow(kind: .spacer) }

    // Fresh copy with a new id (so copied rows stay independent across months).
    func duplicated() -> DocRow {
        DocRow(id: UUID(), kind: kind, text: text, hours: hours, bold: bold)
    }
}

struct MonthDoc: Codable, Hashable {
    var rows: [DocRow] = []

    var totalHours: Double {
        rows.reduce(0) { $0 + (($1.kind == .item ? $1.hours : nil) ?? 0) }
    }
}

struct MonthEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var year: Int
    var month: Int            // 1...12
    var ol: MonthDoc = MonthDoc()
    var dl: MonthDoc = MonthDoc()
    // Reduce this month's invoice by the hours missing from the DL. Optional so
    // that listy.json files written before this field existed still decode.
    var feeCut: Bool? = nil

    var ym: Int { year * 100 + month }

    func doc(_ kind: DocKind) -> MonthDoc { kind == .ol ? ol : dl }

    var czLabel: String { "\(CzCal.monthName(month)) \(year)" }
}

struct CatalogEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var category: String
    var item: String
}

struct ListyData: Codable {
    var months: [MonthEntry] = []
    var catalog: [CatalogEntry] = []
    var personName: String = "Jan Hanák"
    var ico: String = "05884217"
    var place: String = "V Praze"
}

enum CzCal {
    static let months = ["", "leden", "únor", "březen", "duben", "květen",
                         "červen", "červenec", "srpen", "září", "říjen",
                         "listopad", "prosinec"]

    static func monthName(_ m: Int) -> String {
        (1...12).contains(m) ? months[m] : "\(m)"
    }

    // Advance one month with year rollover.
    static func next(year: Int, month: Int) -> (year: Int, month: Int) {
        month == 12 ? (year + 1, 1) : (year, month + 1)
    }
}

// Format hours (and CZK amounts) without a trailing ".0" — whole numbers are
// the common case; otherwise up to two decimals ("92718.75", "0.5").
func formatHours(_ h: Double?) -> String {
    guard let h else { return "" }
    if h == h.rounded() { return String(Int(h)) }
    var s = String(format: "%.2f", h)
    if s.hasSuffix("0") { s.removeLast() }
    return s
}

// Monthly hour target the OL/DL total is checked against. The contract went
// from 128 to 129 hours starting September 2026; earlier months keep 128 so
// their (correct) totals aren't flagged. The Settings value applies from the
// change onwards.
enum ListyTarget {
    static let legacyHours: Double = 128
    static let currentFromYM = 2026_09

    static func hours(for month: MonthEntry, current: Double) -> Double {
        month.ym < currentFromYM ? legacyHours : current
    }
}

// Fee reduction for hours missing from the DL. Since September 2026 the monthly
// target includes one bonus hour, which counts neither as missing nor in the
// hourly rate: 129 h target → 128 h, 92720 / 128 per hour. Earlier months had
// no bonus hour, so their 128 h apply as they are.
enum FeeCut {
    static let bonusHours: Double = 1

    static func baseHours(for month: MonthEntry, targetHours: Double) -> Double {
        let target = ListyTarget.hours(for: month, current: targetHours)
        return month.ym < ListyTarget.currentFromYM ? target : target - bonusHours
    }

    static func missingHours(for month: MonthEntry, targetHours: Double) -> Double {
        let missing = max(0, baseHours(for: month, targetHours: targetHours) - month.dl.totalHours)
        return (missing * 100).rounded() / 100
    }

    // CZK to take off, rounded to whole crowns.
    static func amount(for month: MonthEntry, baseAmount: Double, targetHours: Double) -> Double {
        let base = baseHours(for: month, targetHours: targetHours)
        guard base > 0 else { return 0 }
        return (missingHours(for: month, targetHours: targetHours) * baseAmount / base).rounded()
    }
}
