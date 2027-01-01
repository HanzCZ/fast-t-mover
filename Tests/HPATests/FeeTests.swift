import XCTest
@testable import HPA

final class FeeTests: XCTestCase {
    private func month(_ year: Int, _ month: Int, dl hours: Double?) -> MonthEntry {
        var m = MonthEntry(year: year, month: month)
        if let hours { m.dl.rows = [.item("Práce", hours)] }
        return m
    }

    // Shaped like the Fakturoid API: decimals arrive as strings.
    private func invoice(_ price: String, pausal: Double = 0, bonus: Bool = false) -> FakturoidClient.Invoice {
        var lines: [[String: Any]] = [[
            "name": FakturoidConfig.lineText(month: 11, year: 2026, pausal: pausal),
            "quantity": "1.0", "unit_price": price,
        ]]
        if bonus {
            lines.append(["name": FakturoidConfig.bonusLineText, "quantity": "1.0", "unit_price": "30000.0"])
        }
        return .init(["id": 1, "number": "2026-0001", "status": "open", "lines": lines])
    }

    private func check(_ inv: FakturoidClient.Invoice, _ m: MonthEntry?) -> Bool {
        if case .ok = InvoiceCheck.compare(inv, month: m, baseAmount: 92720, targetHours: 129) { return true }
        return false
    }

    func testCutForMissingHours() {
        let cases: [(Double, Double, Double)] = [
            (130, 0, 0), (129, 0, 0), (128, 1, 719), (127, 2, 1438), (120, 9, 6469),
        ]
        for (hours, missing, cut) in cases {
            let got = FeeCut.missingHours(for: month(2026, 11, dl: hours), targetHours: 129)
            XCTAssertEqual(got, missing)
            XCTAssertEqual(FeeCut.amount(missing: got, baseAmount: 92720, targetHours: 129), cut)
        }
        XCTAssertEqual(FeeCut.missingHours(for: month(2026, 8, dl: 128), targetHours: 129), 0)
    }

    func testMonthSavedBeforeFeeCutStillDecodes() throws {
        let json = #"{"id":"7B0F5E0E-3A57-4B52-9C39-0A3B6C5D1E2F","year":2026,"month":10,"ol":{"rows":[]},"dl":{"rows":[]}}"#
        XCTAssertNil(try JSONDecoder().decode(MonthEntry.self, from: Data(json.utf8)).feeCut)
    }

    func testBonusLineDescription() {
        XCTAssertEqual(FakturoidConfig.bonusLine(""), "Vícepráce")
        XCTAssertEqual(FakturoidConfig.bonusLine(" \n "), "Vícepráce")
        XCTAssertEqual(FakturoidConfig.bonusLine("migrace dat"), "Vícepráce: migrace dat")
        XCTAssertEqual(FakturoidConfig.bonusLine("migrace dat\n školení \n"), "Vícepráce: migrace dat, školení")
    }

    func testInvoiceMatchesDL() {
        XCTAssertTrue(check(invoice("92720.0"), month(2026, 11, dl: 129)))
        XCTAssertTrue(check(invoice("95390.0", pausal: 2670), month(2026, 11, dl: 129)))
        XCTAssertTrue(check(invoice("95390.0", pausal: 2670, bonus: true), month(2026, 9, dl: 129)))
        XCTAssertTrue(check(invoice("88921.0", pausal: 2670), month(2026, 11, dl: 120)))
        XCTAssertTrue(check(invoice("94670.0", pausal: 2670), month(2026, 8, dl: 128)))
    }

    func testInvoiceDiffersFromDL() {
        XCTAssertFalse(check(invoice("92720.0"), month(2026, 11, dl: 128)))
        XCTAssertFalse(check(invoice("86251.0"), month(2026, 11, dl: 129)))
        XCTAssertFalse(check(invoice("93720.0", pausal: 1000), month(2026, 11, dl: 129)))
        XCTAssertFalse(check(invoice("92720.0"), month(2026, 11, dl: nil)))
        XCTAssertFalse(check(invoice("92720.0"), nil))
    }
}
