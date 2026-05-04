import SwiftUI

struct LoginView: View {
    @Environment(AppState.self) private var appState
    @State private var authVM = AuthViewModel()
    @State private var showPrivacy = false

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#1a1a2e"), Color(hex: "#16213e")],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Logo & Title
                VStack(spacing: 16) {
                    Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(
                            LinearGradient(colors: [.blue, .cyan], startPoint: .top, endPoint: .bottom)
                        )

                    Text("Countin")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    Text("讓你的資金自己說話")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.6))
                }

                Spacer()

                // Feature highlights
                VStack(spacing: 12) {
                    FeatureRow(icon: "envelope.fill", text: "自動讀取銀行通知信件")
                    FeatureRow(icon: "chart.pie.fill", text: "智慧分析資金流向")
                    FeatureRow(icon: "lock.shield.fill", text: "資料僅存於您的裝置")
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 40)

                // Sign in button
                Button(action: { authVM.signIn() }) {
                    HStack(spacing: 12) {
                        if authVM.isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                                .scaleEffect(0.9)
                        } else {
                            Image(systemName: "globe")
                                .font(.body.weight(.semibold))
                        }
                        Text(authVM.isLoading ? "連結中..." : "使用 Google 帳號登入")
                            .font(.body.weight(.semibold))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 32)
                .disabled(authVM.isLoading)

                if let error = authVM.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                        .padding(.top, 8)
                }

                // Privacy notice
                Button(action: { showPrivacy = true }) {
                    Text("我們只讀取銀行通知信件，不儲存您的個人信件。了解更多")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 16)
                }

                Spacer().frame(height: 16)
            }
        }
        .onAppear {
            authVM.appState = appState
        }
        .sheet(isPresented: $showPrivacy) {
            PrivacyExplainerView()
        }
    }
}

private struct FeatureRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundColor(.blue)
                .frame(width: 28)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.75))
            Spacer()
        }
    }
}

struct PrivacyExplainerView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PrivacySection(
                        icon: "envelope.badge.shield.half.filled",
                        title: "我們如何使用您的 Gmail",
                        text: "Countin 只會讀取由銀行寄出的交易通知信件。我們透過以下寄件者篩選：玉山、台新、富邦、國泰世華、中信等台灣主要銀行的官方通知信箱。您的私人信件、寄件備份、其他郵件一律不會被存取。"
                    )
                    PrivacySection(
                        icon: "iphone.and.arrow.forward",
                        title: "資料只存在您的裝置",
                        text: "所有信件解析作業均在您的 iPhone 本地完成。解析後的交易資料以 AES-256-GCM 加密儲存於您的裝置，不會上傳至任何伺服器。"
                    )
                    PrivacySection(
                        icon: "hand.raised.fill",
                        title: "您隨時可以撤銷授權",
                        text: "您可以在「設定」頁面隨時中斷 Gmail 連結，或在 Google 帳號設定中撤銷 Countin 的存取權限。"
                    )
                }
                .padding(24)
            }
            .navigationTitle("隱私說明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }
}

private struct PrivacySection: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
