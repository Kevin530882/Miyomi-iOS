import SwiftUI
import UIKit

/// Floating Liquid Glass pill tab bar preserved as requested, harmonized with the active Material 3 palette.
struct FloatingGlassTabBar: View {
    @Binding var selectedTab: AppTab
    var badges: [AppTab: Int] = [:]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.miyomiPalette) private var palette
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                tabButton(for: tab)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background {
            ZStack {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.10), Color.black.opacity(0.24)]
                                : [Color.white.opacity(0.52), Color.white.opacity(0.22)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.32), Color.white.opacity(0.08), Color.white.opacity(0.18)]
                            : [Color.white.opacity(0.95), Color.white.opacity(0.45), Color.black.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.16),
            radius: 18,
            x: 0,
            y: 8
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main navigation")
    }

    @ViewBuilder
    private func tabButton(for tab: AppTab) -> some View {
        let isSelected = selectedTab == tab
        let activeColor = palette.primary
        let inactiveColor = palette.onSurface.opacity(0.76)
        let badgeCount = badges[tab] ?? 0

        Button {
            if selectedTab != tab {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                    selectedTab = tab
                }
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                        .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 28, height: 22)

                    if badgeCount > 0 {
                        Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(palette.onPrimary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.primary))
                            .offset(x: 9, y: -5)
                    }
                }

                Text(tab.title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? activeColor : inactiveColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.14)
                                : Color.black.opacity(0.075)
                        )
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark
                                        ? Color.white.opacity(0.16)
                                        : Color.white.opacity(0.55),
                                    lineWidth: 0.6
                                )
                        }
                        .matchedGeometryEffect(id: "active-tab-pill", in: pillNamespace)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(tab.title)
        .accessibilityValue(badgeCount > 0 ? "\(badgeCount) new" : "")
    }
}
