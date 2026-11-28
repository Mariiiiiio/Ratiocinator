import Foundation

extension Date {
    var relativeString: String {
        relativeString(locale: AppLanguage.currentLocale)
    }

    func relativeString(locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        formatter.unitsStyle = .full
        return formatter.localizedString(for: self, relativeTo: Date())
    }

    var shortDateString: String {
        shortDateString(locale: AppLanguage.currentLocale)
    }

    func shortDateString(locale: Locale) -> String {
        let f = DateFormatter()
        f.dateFormat = locale.ratiocinatorUsesEnglish ? "MMM d, HH:mm" : "MM/dd HH:mm"
        f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return f.string(from: self)
    }

    var monthDayString: String {
        monthDayString(locale: AppLanguage.currentLocale)
    }

    func monthDayString(locale: Locale) -> String {
        let f = DateFormatter()
        f.dateFormat = locale.ratiocinatorUsesEnglish ? "MMM d" : "M月d日"
        f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return f.string(from: self)
    }

    var yearMonthString: String {
        yearMonthString(locale: AppLanguage.currentLocale)
    }

    func yearMonthString(locale: Locale) -> String {
        let f = DateFormatter()
        f.dateFormat = locale.ratiocinatorUsesEnglish ? "MMMM yyyy" : "yyyy年MM月"
        f.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return f.string(from: self)
    }

    var isoDateString: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: self)
    }

    var isToday: Bool { Calendar.current.isDateInToday(self) }
    var isThisMonth: Bool {
        Calendar.current.isDate(self, equalTo: Date(), toGranularity: .month)
    }

    var startOfMonth: Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: self)
        return cal.date(from: comps) ?? self
    }
}
