import SwiftUI

/// At-a-glance 待收款 / 待付款 summary on the Dashboard. Tap-through to the full
/// LoanListView. When no loans exist, prompts the user to add the first one.
struct LoanSummaryCard: View {
    @Environment(\.locale) private var locale

    let receivable: Double         // 待收款
    let payable: Double            // 待付款
    let outstandingLoans: [Loan]

    private var preview: [Loan] {
        // Soonest-due first; loans without a due date sort last.
        Array(outstandingLoans.sorted { lhs, rhs in
            switch (lhs.dueDate, rhs.dueDate) {
            case (let l?, let r?): return l < r
            case (_?, nil):        return true
            case (nil, _?):        return false
            default:               return lhs.loanDate > rhs.loanDate
            }
        }.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text(locale.ratiocinatorUsesEnglish ? "Loans" : "借還款")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    LoanListView()
                } label: {
                    HStack(spacing: 2) {
                        Text(outstandingLoans.isEmpty && receivable == 0 && payable == 0
                             ? (locale.ratiocinatorUsesEnglish ? "Add" : "新增")
                             : (locale.ratiocinatorUsesEnglish ? "Manage" : "管理"))
                            .font(.subheadline)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .foregroundStyle(DesignTokens.Color.accent)
                }
            }

            if outstandingLoans.isEmpty && receivable == 0 && payable == 0 {
                emptyState
            } else {
                HStack(spacing: DesignTokens.Spacing.md) {
                    metric(title: locale.ratiocinatorUsesEnglish ? "Receivable" : "待收款",
                           amount: receivable, color: DesignTokens.Color.income)
                    metric(title: locale.ratiocinatorUsesEnglish ? "Payable" : "待付款",
                           amount: payable, color: DesignTokens.Color.expense)
                }
                if !preview.isEmpty {
                    Divider()
                    VStack(spacing: DesignTokens.Spacing.sm) {
                        ForEach(preview) { loan in
                            previewRow(loan)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private func metric(title: String, amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(amount.twdString(locale: locale))
                .font(DesignTokens.Typography.amountHero(size: 22))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input, style: .continuous))
    }

    private func previewRow(_ loan: Loan) -> some View {
        let tint = loan.kind == .lend ? DesignTokens.Color.income : DesignTokens.Color.expense
        return HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: loan.kind == .lend ? "arrow.up.forward" : "arrow.down.backward")
                .font(.caption)
                .foregroundStyle(tint)
            Text(loan.counterparty)
                .font(.subheadline.weight(.medium))
            Spacer()
            if let days = loan.daysUntilDue() {
                Text(RatiocinatorL10n.daysLabel(days, locale: locale))
                    .font(.caption2)
                    .foregroundStyle(loan.isOverdue ? DesignTokens.Color.expense : DesignTokens.Color.textSecondary)
            }
            Text(loan.outstandingAmount.twdString(locale: locale))
                .font(DesignTokens.Typography.amountInline(size: 13))
                .foregroundStyle(tint)
        }
    }

    private var emptyState: some View {
        NavigationLink {
            LoanListView()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "arrow.left.arrow.right.circle")
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(locale.ratiocinatorUsesEnglish ? "Track loans" : "記錄借還款")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text(locale.ratiocinatorUsesEnglish ? "Money lent out or borrowed" : "借出或借入的款項")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                Spacer()
            }
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
        .buttonStyle(.plain)
    }
}
