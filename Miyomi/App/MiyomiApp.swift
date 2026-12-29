import LocalAuthentication
import SwiftUI

@main
struct MiyomiApp: App {
    @State private var store = AppStore()
    @State private var isUnlocked = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MiyomiThemedRoot(store: store, isUnlocked: $isUnlocked)
                .environment(store)
                .preferredColorScheme(store.preferences.themeMode.colorScheme)
                .task {
                    if store.preferences.appLockEnabled && !isUnlocked {
                        await authenticate()
                    } else {
                        isUnlocked = true
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active, store.cloudSync?.automaticSync == true else { return }
                    Task { await store.cloudSync?.syncNow() }
                }
        }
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

private struct MiyomiThemedRoot: View {
    let store: AppStore
    @Binding var isUnlocked: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var palette: MiyomiPalette {
        MiyomiTheme.palette(
            for: colorScheme,
            theme: store.preferences.colorTheme,
            amoled: store.preferences.amoledDarkMode
        )
    }

    var body: some View {
        Group {
            if store.preferences.appLockEnabled && !isUnlocked {
                lockScreen
            } else {
                RootTabView()
            }
        }
        .environment(\.miyomiPalette, palette)
        .tint(palette.primary)
        .background(palette.background)
    }

    private var lockScreen: some View {
        VStack(spacing: 20) {
            MiyomiLogoView(height: 68)
            Text("Miyomi is Locked")
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.onBackground)
            Button {
                Task {
                    let context = LAContext()
                    let ok = (try? await context.evaluatePolicy(
                        .deviceOwnerAuthentication,
                        localizedReason: "Unlock Miyomi"
                    )) ?? false
                    isUnlocked = ok
                }
            } label: {
                Label("Unlock with Face ID / Passcode", systemImage: "lock.open")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.primary)
            .foregroundStyle(palette.onPrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.background.ignoresSafeArea())
    }
}
