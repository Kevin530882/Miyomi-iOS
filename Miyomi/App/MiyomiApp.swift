import LocalAuthentication
import SwiftUI

@main
struct MiyomiApp: App {
    @State private var store = AppStore()
    @State private var isUnlocked = false

    var body: some Scene {
        WindowGroup {
            Group {
                if store.preferences.appLockEnabled && !isUnlocked {
                    lockScreen
                } else {
                    RootTabView()
                }
            }
            .environment(store)
            .preferredColorScheme(store.preferences.themeMode.colorScheme)
            .task {
                if store.preferences.appLockEnabled && !isUnlocked {
                    await authenticate()
                } else {
                    isUnlocked = true
                }
            }
        }
    }

    private var lockScreen: some View {
        VStack(spacing: 20) {
            MiyomiLogoView(height: 68)
            Text("Miyomi is Locked")
                .font(.title3.weight(.semibold))
            Button {
                Task { await authenticate() }
            } label: {
                Label("Unlock with Face ID / Passcode", systemImage: "lock.open")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(MiyomiTheme.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private func authenticate() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isUnlocked = true
            return
        }
        let ok = (try? await context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "Unlock Miyomi"
        )) ?? false
        isUnlocked = ok
    }
}
