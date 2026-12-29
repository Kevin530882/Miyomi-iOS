import SwiftUI

enum ScreenTabSwipe {
    static func destination(current: Int, count: Int, horizontal: CGFloat, vertical: CGFloat, rightToLeft: Bool = false) -> Int? {
        guard count > 1, (0..<count).contains(current),
              abs(horizontal) >= 50, abs(horizontal) > abs(vertical) * 1.5 else { return nil }
        let forward = (horizontal < 0) != rightToLeft
        let next = current + (forward ? 1 : -1)
        return (0..<count).contains(next) ? next : nil
    }
}

private struct ScreenTabSwipeModifier<Selection: Equatable>: ViewModifier {
    @Binding var selection: Selection
    let values: [Selection]
    let enabled: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    // Leave the leading-edge navigation-back gesture to NavigationStack.
                    guard enabled, value.startLocation.x >= 24,
                          let current = values.firstIndex(of: selection),
                          let next = ScreenTabSwipe.destination(
                            current: current, count: values.count,
                            horizontal: value.translation.width, vertical: value.translation.height,
                            rightToLeft: layoutDirection == .rightToLeft
                          ) else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { selection = values[next] }
                },
                including: enabled ? .all : .subviews
            )
    }
}

extension View {
    func screenTabSwipe<Selection: Equatable>(selection: Binding<Selection>, values: [Selection], enabled: Bool = true) -> some View {
        modifier(ScreenTabSwipeModifier(selection: selection, values: values, enabled: enabled))
    }
}
