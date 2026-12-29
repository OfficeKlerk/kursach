import DesignSystem
import SwiftUI

struct WelcomeView: View {
    let show: (AuthRoute) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 54)
            VStack(spacing: 10) {
                Wordmark(size: 38)
                BrushStroke()
                    .fill(BuddyStyle.yellow)
                    .frame(width: 174, height: 12)
                    .offset(x: 37, y: -7)
                    .accessibilityHidden(true)
                Text("учись, объединяйся")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(BuddyStyle.pink)
            }
            .overlay(alignment: .topTrailing) {
                Star().fill(BuddyStyle.yellow)
                    .frame(width: 24, height: 30)
                    .offset(x: 2, y: -36)
                    .accessibilityHidden(true)
            }

            Text("Найди напарника для учёбы\nи разбирайте сложные темы вместе.")
                .font(.body)
                .foregroundStyle(BuddyStyle.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.top, 32)
            Spacer(minLength: 52)
            VStack(spacing: 12) {
                Button("Начать") { show(.registration) }
                    .buttonStyle(PillStyle(BuddyStyle.green))
                Button("О приложении") { show(.about) }
                    .buttonStyle(PillStyle(BuddyStyle.pink))
                SwitchAccountButton(signIn: true) { show(.signIn) }
            }
            .padding(.bottom, 92)
        }
    }
}

private struct BrushStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                          control: CGPoint(x: rect.midX, y: -rect.midY))
        path.addQuadCurve(to: CGPoint(x: 0, y: rect.maxY),
                          control: CGPoint(x: rect.midX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

struct Planet: View {
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let depth = min(95, height * 0.13)
            Ellipse()
                .fill(LinearGradient(colors: [BuddyStyle.green, .black], startPoint: .top, endPoint: .center))
                .overlay(Ellipse().stroke(BuddyStyle.green, lineWidth: 2))
                .frame(width: width * 1.55, height: depth * 2.8)
                .rotationEffect(.degrees(-5))
                .position(x: width * 0.54, y: height + depth * 0.4)
            Star().fill(BuddyStyle.green)
                .frame(width: 19, height: 23)
                .position(x: width * 0.11, y: height * 0.17)
            Star().fill(BuddyStyle.pink)
                .frame(width: 22, height: 29)
                .position(x: width * 0.76, y: height - depth - 25)
            Star().fill(BuddyStyle.yellow)
                .frame(width: 11, height: 14)
                .position(x: width * 0.83, y: height - depth - 36)
        }
        .ignoresSafeArea()
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
