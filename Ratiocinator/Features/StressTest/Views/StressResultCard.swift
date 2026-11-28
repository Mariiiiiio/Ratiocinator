import SwiftUI

/// Shared verdict card for a stress assessment — used by the 壓力測試 page and the
/// post-save impact notification. Colored by level, with the post-purchase trough,
/// 30/60/90-day water levels, daily-living impact, reason, and an alternative.
struct StressResultCard: View {
    @Environment(\.locale) private var locale
    let assessment: StressAssessment

    private var en: Bool { locale.ratiocinatorUsesEnglish }
    private var a: StressAssessment { assessment }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: levelIcon(a.level))
                    .font(.title2)
                    .foregroundStyle(levelColor(a.level))
                Text(levelTitle(a.level))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(levelColor(a.level))
            }

            metric(en ? "Lowest balance after buying" : "購買後最低餘額",
                   a.troughBalance.twdString(locale: locale),
                   sub: dateString(a.troughDate),
                   color: a.troughBalance < a.emergencyFund ? DesignTokens.Color.expense : DesignTokens.Color.textPrimary)

            if let shortfallDate = a.firstShortfallDate, a.shortfallBelowFund != nil {
                metric(en ? "First dips below emergency fund" : "首次低於緊急預備金",
                       dateString(shortfallDate), sub: nil, color: DesignTokens.Color.expense)
            }

            HStack(spacing: DesignTokens.Spacing.md) {
                waterPill(en ? "30d" : "30天", a.water30, fund: a.emergencyFund)
                waterPill(en ? "60d" : "60天", a.water60, fund: a.emergencyFund)
                waterPill(en ? "90d" : "90天", a.water90, fund: a.emergencyFund)
            }

            metric(en ? "Daily spending allowance this month" : "本月每日可用生活費",
                   "\(a.dailyLivingBefore.twdString(locale: locale)) → \(a.dailyLivingAfter.twdString(locale: locale))",
                   sub: nil, color: DesignTokens.Color.textPrimary)

            Divider()

            Text(reasonText(a))
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Label(suggestionText(a), systemImage: "arrow.turn.down.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(levelColor(a.level))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.lg)
        .background(levelColor(a.level).opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).stroke(levelColor(a.level).opacity(0.5), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
    }

    private func metric(_ title: String, _ value: String, sub: String?, color: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
                if let sub { Text(sub).font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary) }
            }
            Spacer()
            Text(value)
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(color)
        }
    }

    private func waterPill(_ label: String, _ value: Double, fund: Double) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(DesignTokens.Color.textSecondary)
            Text(value.twdString(locale: locale))
                .font(.caption.weight(.semibold))
                .foregroundStyle(value < fund ? DesignTokens.Color.expense : DesignTokens.Color.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
    }

    private func reasonText(_ a: StressAssessment) -> String {
        switch a.level {
        case .red:
            var s = en
                ? "After spending \(a.purchase.twdString(locale: locale)), cash is projected to fall to \(a.troughBalance.twdString(locale: locale)) by \(dateString(a.troughDate))"
                : "購買 \(a.purchase.twdString(locale: locale)) 後，可用資金預計在 \(dateString(a.troughDate)) 降至 \(a.troughBalance.twdString(locale: locale))"
            if let cause = a.troughCause {
                s += en ? ", largely due to \(cause)" : "，主要受「\(cause)」影響"
            }
            if let gap = a.shortfallBelowFund {
                s += en ? ". That dips ~\(gap.twdString(locale: locale)) into your emergency fund."
                        : "，將動用緊急預備金約 \(gap.twdString(locale: locale))。"
            } else { s += "。" }
            return s
        case .yellow:
            return en
                ? "Not negative, but your daily allowance this month drops from \(a.dailyLivingBefore.twdString(locale: locale)) to \(a.dailyLivingAfter.twdString(locale: locale)) — it eats into living costs or savings."
                : "不會立即負數，但本月每日可用生活費將由 \(a.dailyLivingBefore.twdString(locale: locale)) 降至 \(a.dailyLivingAfter.twdString(locale: locale))，可能侵蝕生活費或儲蓄目標。"
        case .green:
            return en
                ? "After buying, your lowest point still holds \(a.troughBalance.twdString(locale: locale)) — above your safe line."
                : "購買後最低水位仍有 \(a.troughBalance.twdString(locale: locale))，高於安全線。"
        }
    }

    private func suggestionText(_ a: StressAssessment) -> String {
        switch a.level {
        case .red:
            if a.safeToSpend > 0 {
                return en ? "Delay this, or keep it under \(a.safeToSpend.twdString(locale: locale))."
                          : "建議延後此筆消費，或將金額降至 \(a.safeToSpend.twdString(locale: locale)) 以下。"
            }
            return en ? "Delay this purchase or top up cash first." : "建議先補足現金或延後此筆消費。"
        case .yellow:
            return en ? "Doable, but rein in other spending this month." : "可進行，但建議同時控制其他開銷。"
        case .green:
            return en ? "Safe to buy." : "可安心購買。"
        }
    }

    private func levelColor(_ l: StressLevel) -> Color {
        switch l {
        case .green: DesignTokens.Color.income
        case .yellow: DesignTokens.Color.warning
        case .red: DesignTokens.Color.expense
        }
    }
    private func levelIcon(_ l: StressLevel) -> String {
        switch l {
        case .green: "checkmark.circle.fill"
        case .yellow: "exclamationmark.triangle.fill"
        case .red: "xmark.octagon.fill"
        }
    }
    private func levelTitle(_ l: StressLevel) -> String {
        switch l {
        case .green: en ? "Looks affordable" : "目前可購買"
        case .yellow: en ? "Caution" : "需要注意"
        case .red: en ? "Not recommended" : "目前不建議購買"
        }
    }

    private func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = en ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hant_TW")
        f.dateFormat = en ? "MMM d" : "M月d日"
        return f.string(from: date)
    }
}
