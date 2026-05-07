import Foundation

extension String {
    static func privateAmount(_ visibleText: String, hidden: Bool) -> String {
        hidden ? "NT$****" : visibleText
    }
}
