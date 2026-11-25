import SwiftUI

/// 首頁之前的獨立登入頁：未登入 Google 時顯示單一「使用 Google 帳號登入」按鈕；已登入時會直接跳過此頁。
struct SignInGateView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingSignIn = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color.newsPlayerBackdrop, Color(red: 0.05, green: 0.08, blue: 0.14)]
                    : [Color.newsBackground, Color.newsSurface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.newsRed)
                            .frame(width: 84, height: 84)
                            .shadow(color: Color.newsRed.opacity(0.32), radius: 18, y: 8)
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    VStack(spacing: 8) {
                        Text("新聞直播")
                            .font(.largeTitle.bold())
                        Text("全球新聞即時直播・一點即看")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if store.authState == .checking {
                    ProgressView()
                        .controlSize(.regular)
                        .padding(.bottom, 44)
                } else {
                    VStack(spacing: 14) {
                        Button {
                            showingSignIn = true
                        } label: {
                            HStack(spacing: 12) {
                                GoogleMark()
                                Text("使用 Google 帳號登入")
                                    .font(.headline)
                                    .foregroundStyle(Color(red: 0.12, green: 0.13, blue: 0.15))
                            }
                            .frame(maxWidth: 340)
                            .frame(height: 54)
                            .background(.white, in: Capsule())
                            .overlay {
                                Capsule()
                                    .stroke(.black.opacity(colorScheme == .dark ? 0.0 : 0.12), lineWidth: 1)
                            }
                            .shadow(color: .black.opacity(0.14), radius: 12, y: 5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("使用 Google 帳號登入")

                        Text("登入狀態儲存在本機，可於設定清除。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 40)
                }
            }
            .frame(maxWidth: 480)
        }
        #if os(macOS)
        .sheet(isPresented: $showingSignIn) {
            YouTubeSignInView {
                store.markSignedIn()
            }
        }
        #else
        .fullScreenCover(isPresented: $showingSignIn) {
            YouTubeSignInView {
                store.markSignedIn()
            }
        }
        #endif
    }
}

private struct GoogleMark: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(red: 0.92, green: 0.26, blue: 0.21),
                            Color(red: 0.98, green: 0.74, blue: 0.02),
                            Color(red: 0.20, green: 0.66, blue: 0.33),
                            Color(red: 0.26, green: 0.52, blue: 0.96),
                            Color(red: 0.92, green: 0.26, blue: 0.21)
                        ],
                        center: .center
                    )
                )
                .frame(width: 22, height: 22)
            Circle()
                .fill(.white)
                .frame(width: 14, height: 14)
            Text("G")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.26, green: 0.52, blue: 0.96))
        }
        .accessibilityHidden(true)
    }
}
