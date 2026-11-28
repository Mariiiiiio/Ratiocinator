import XCTest
@testable import Countin

/// Guards the home-currency relabel: `twdString` follows the setting, while
/// `money(code:)` always honours the explicit currency (per-holding amounts).
final class CurrencyFormattingTests: XCTestCase {
    private let key = AppCurrency.storageKey
    private let en = Locale(identifier: "en_US")

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: key)
        super.tearDown()
    }

    func test_default_isTWD_andFormatsNTDollarWithNoDecimals() {
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(AppCurrency.current, .twd)
        let s = 1234.0.twdString(locale: en)
        XCTAssertTrue(s.contains("NT$"), s)
        XCTAssertTrue(s.contains("1,234"), s)
        XCTAssertFalse(s.contains("."), "TWD shows 0 decimals: \(s)")
    }

    func test_homeCurrencyUSD_relabelsTwdString() {
        UserDefaults.standard.set(AppCurrency.usd.rawValue, forKey: key)
        let s = 1234.0.twdString(locale: en)
        XCTAssertTrue(s.contains("$"), s)
        XCTAssertFalse(s.contains("NT$"), s)
    }

    func test_jpyHome_usesYenWithNoDecimals() {
        UserDefaults.standard.set(AppCurrency.jpy.rawValue, forKey: key)
        let s = 1500.0.twdString(locale: en)
        XCTAssertTrue(s.contains("¥"), s)
        XCTAssertFalse(s.contains("."), s)
    }

    func test_money_explicitCurrency_independentOfHomeSetting() {
        UserDefaults.standard.set(AppCurrency.usd.rawValue, forKey: key)
        // An explicit TWD amount must still render NT$, not the USD home symbol.
        let twd = 1000.0.money("TWD", locale: en)
        XCTAssertTrue(twd.contains("NT$"), twd)
        // Explicit USD renders with "$".
        let usd = 12.5.money("USD", locale: en)
        XCTAssertTrue(usd.contains("$"), usd)
    }
}
