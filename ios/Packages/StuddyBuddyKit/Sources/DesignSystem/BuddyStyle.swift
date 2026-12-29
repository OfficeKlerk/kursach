import SwiftUI

public enum BuddyStyle {
    public static let pink = Color(red: 0.91, green: 0.56, blue: 0.72)
    public static let green = Color(red: 0.78, green: 0.90, blue: 0.69)
    public static let yellow = Color(red: 0.95, green: 0.89, blue: 0.63)
    public static let surface = Color(red: 0.16, green: 0.16, blue: 0.17)
    public static let muted = Color(red: 0.73, green: 0.72, blue: 0.76)

    public static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded).width(.expanded)
    }
}

public struct Night: View {
    public init() {}

    public var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [BuddyStyle.pink.opacity(0.18), .clear],
                           center: .init(x: 0.93, y: 0.04), startRadius: 0, endRadius: 164)
            RadialGradient(colors: [BuddyStyle.green.opacity(0.12), .clear],
                           center: .init(x: 0.05, y: 1.05), startRadius: 0, endRadius: 175)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

public struct Star: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        let north = CGPoint(x: rect.midX, y: rect.minY)
        var path = Path()
        path.move(to: north)
        for corner in [CGPoint(x: rect.maxX, y: rect.midY), CGPoint(x: rect.midX, y: rect.maxY),
                       CGPoint(x: rect.minX, y: rect.midY), north] {
            path.addQuadCurve(to: corner, control: middle)
        }
        path.closeSubpath()
        return path
    }
}

public struct Wordmark: View {
    private let size: CGFloat

    public init(size: CGFloat = 34) { self.size = size }

    public var body: some View {
        HStack(spacing: size * 0.15) {
            Text("Studdy").foregroundStyle(.white)
            Text("Buddy").foregroundStyle(BuddyStyle.pink)
        }
        .font(BuddyStyle.title(size))
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Studdy Buddy")
    }
}

public struct PillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    private let color: Color
    public init(_ color: Color = .white) { self.color = color }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BuddyStyle.title(16))
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Color.black : BuddyStyle.muted)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isEnabled ? color : BuddyStyle.surface, in: Capsule())
            .opacity(configuration.isPressed ? 0.77 : 1)
            .contentShape(Capsule())
    }
}

public struct BuddyBack: View {
    private let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Назад")
    }
}
