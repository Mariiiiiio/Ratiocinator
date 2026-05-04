import Foundation

enum BankConstants {
    // MARK: - Bank Codes
    enum Code {
        static let esun    = "esun"
        static let taishin = "taishin"
        static let fubon   = "fubon"
        static let cathay  = "cathay"
        static let ctbc    = "ctbc"
        static let yuanta  = "yuanta"     // 元大
        static let mega    = "mega"       // 兆豐
        static let land    = "land"       // 土地銀行
    }

    // MARK: - Display Names
    static let displayNames: [String: String] = [
        Code.esun:    "玉山銀行",
        Code.taishin: "台新銀行",
        Code.fubon:   "富邦銀行",
        Code.cathay:  "國泰世華銀行",
        Code.ctbc:    "中信銀行",
        Code.yuanta:  "元大銀行",
        Code.mega:    "兆豐銀行",
        Code.land:    "土地銀行"
    ]

    // MARK: - Known Sender Domains (for Gmail query)
    static let knownSenderDomains: [String] = [
        "email.esunbank.com.tw",
        "esunbank.com.tw",
        "taishinbank.com.tw",
        "fubon.com",
        "cathaybk.com.tw",
        "ctbcbank.com",
        "yuantabank.com.tw",
        "megabank.com.tw",
    ]

    // MARK: - Sender → Bank Code mapping
    static func bankCode(fromSender sender: String) -> String? {
        let lower = sender.lowercased()
        if lower.contains("esun") || lower.contains("esunbank") { return Code.esun }
        if lower.contains("taishin") { return Code.taishin }
        if lower.contains("fubon") { return Code.fubon }
        if lower.contains("cathay") || lower.contains("cathaybk") { return Code.cathay }
        if lower.contains("ctbc") || lower.contains("ctbcbank") { return Code.ctbc }
        if lower.contains("yuanta") { return Code.yuanta }
        if lower.contains("mega") { return Code.mega }
        return nil
    }

    // MARK: - Investment Account Identifiers (broker names)
    static let investmentKeywords: [String] = [
        "證券", "投信", "基金", "stocks", "broker",
        "元大證券", "富邦證券", "永豐金證券", "凱基證券",
        "國泰綜合證券", "中信證券", "台新證券", "玉山證券"
    ]
}
