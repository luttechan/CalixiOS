import SwiftUI
import UIKit

struct VesperIntro: View {
    let showcase: Bool
    let onFinished: () -> Void
    @State private var drawn = false
    @State private var revealed = false

    var body: some View {
        let showMark = drawn || showcase
        let showTitle = revealed || showcase
        ZStack {
            Color(red: 0.045, green: 0.051, blue: 0.10)
                .ignoresSafeArea()

            RadialGradient(
                colors: [Color(hue: 0.73, saturation: 0.57, brightness: 0.48).opacity(0.6), .clear],
                center: .init(x: 0.34, y: 0.39), startRadius: 8, endRadius: 340
            )
            .opacity(showMark ? 1 : 0)
            .ignoresSafeArea()

            VStack(spacing: 17) {
                ZStack {
                    VesperMark()
                        .trim(from: 0, to: showMark ? 1 : 0)
                        .stroke(
                            LinearGradient(colors: [Color(red: 0.66, green: 0.63, blue: 0.95), .white],
                                           startPoint: .bottomLeading, endPoint: .topTrailing),
                            style: StrokeStyle(lineWidth: 13, lineCap: .square, lineJoin: .bevel)
                        )
                    Image(systemName: "sparkle")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(Color(red: 0.82, green: 0.83, blue: 1))
                        .offset(x: 36, y: -33)
                        .scaleEffect(showTitle ? 1 : 0.65)
                        .opacity(showTitle ? 1 : 0)
                }
                .frame(width: 108, height: 92)
                .accessibilityHidden(true)

                Text(verbatim: "Calix Vesper")
                    .font(.largeTitle.weight(.semibold))
                    .tracking(-0.8)
                    .foregroundStyle(.white)
                    .opacity(showTitle ? 1 : 0)
                    .offset(y: showTitle ? 0 : 6)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard !showcase else { return }
            withAnimation(.easeInOut(duration: 0.53)) { drawn = true }
            try? await Task.sleep(for: .milliseconds(325))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.34)) { revealed = true }
            try? await Task.sleep(for: .milliseconds(655))
            guard !Task.isCancelled else { return }
            onFinished()
        }
    }
}

private struct VesperMark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.width * 0.25, y: rect.height * 0.30))
            path.addLine(to: CGPoint(x: rect.width * 0.50, y: rect.height * 0.78))
            path.addLine(to: CGPoint(x: rect.width * 0.75, y: rect.height * 0.30))
        }
    }
}

struct VesperTabEntrance: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = true

    func body(content: Content) -> some View {
        content
            .opacity(!active || settled || reduceMotion ? 1 : 0.78)
            .offset(y: !active || settled || reduceMotion ? 0 : 7)
            .task(id: active) {
                guard active, !reduceMotion else {
                    settled = true
                    return
                }
                withTransaction(Transaction(animation: nil)) { settled = false }
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.27)) { settled = true }
            }
    }
}

struct VesperPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.74 : 1)
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct VesperBackdrop: View {
    let theme: CalixTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let dark = colorScheme == .dark
        GeometryReader { proxy in
            let spread = max(300, min(proxy.size.width, proxy.size.height) * 1.28)
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                if !reduceTransparency && theme == .vesper && dark {
                    Color.black
                    RadialGradient(colors:[Color(red:0.12,green:0.105,blue:0.20),.clear],
                                   center:.topLeading,startRadius:0,endRadius:spread)
                } else if !reduceTransparency {
                    LinearGradient(
                        colors: dark ? [
                            Color(hue: 0.62, saturation: 0.49, brightness: 0.15),
                            Color(hue: 0.66, saturation: 0.40, brightness: 0.065)
                        ] : [
                            Color(hue: theme.hue, saturation: 0.055, brightness: 0.98),
                            Color(hue: theme.secondaryHue, saturation: 0.06, brightness: 0.955)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    field(theme.hue, at: .init(x: 0.02, y: 0.02), radius: spread, dark: dark)
                    field(theme.secondaryHue, at: .init(x: 1, y: 0.49), radius: spread, dark: dark)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func field(_ hue: Double, at center: UnitPoint, radius: CGFloat, dark: Bool) -> some View {
        RadialGradient(
            colors: [Color(hue: hue, saturation: 0.62, brightness: dark ? 0.57 : 0.92)
                .opacity(dark ? 0.38 : 0.16), .clear],
            center: center, startRadius: 0, endRadius: radius
        )
    }
}

private struct VesperSurface: ViewModifier {
    let featured: Bool
    @Environment(\.vesperTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shell = RoundedRectangle(cornerRadius: featured ? 26 : 20)
        let dark = colorScheme == .dark
        let tint = Color(hue: theme.hue, saturation: 0.54, brightness: dark ? 0.65 : 0.88)
        content
            .background {
                if reduceTransparency {
                    shell.fill(Color(uiColor: .secondarySystemGroupedBackground))
                } else {
                    shell.fill(.thinMaterial)
                        .overlay {
                            shell.fill(LinearGradient(
                                colors: [tint.opacity(featured ? (dark ? 0.25 : 0.15) : 0.06), .clear],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                        }
                }
            }
            .overlay {
                shell.strokeBorder(
                    LinearGradient(colors: [.primary.opacity(dark ? 0.22 : 0.16), .primary.opacity(0.065)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

private struct VesperListBackground: ViewModifier {
    @Environment(\.vesperTheme) private var theme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { VesperBackdrop(theme: theme).ignoresSafeArea() }
    }
}

extension View {
    func vesperListBackground() -> some View { modifier(VesperListBackground()) }

    func vesperSurface(featured: Bool = false) -> some View {
        modifier(VesperSurface(featured: featured))
    }
}

private struct StudySurface: ViewModifier {
    @Environment(\.vesperTheme) private var theme
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).background {
            VesperBackdrop(theme:theme).ignoresSafeArea()
        }
    }
}
extension View {
    func studySurface() -> some View { modifier(StudySurface()) }
}
