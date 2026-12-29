import DesignSystem
import Domain
import SwiftUI

@MainActor
public struct AccessView: View {
    @State private var model: AccessModel
    private let onSignedIn: (BuddyProfile) -> Void

    public init(service: any BuddyService, onSignedIn: @escaping (BuddyProfile) -> Void) {
        _model = State(initialValue: AccessModel(service: service))
        self.onSignedIn = onSignedIn
    }

    public var body: some View {
        VStack(spacing: 0) {
            if model.route != .welcome && model.route != .resumeProfile {
                BuddyBack(action: model.back)
                    .padding(.leading, 8)
                    .frame(maxWidth: 480, alignment: .leading)
            }
            GeometryReader { geometry in
                ScrollView {
                    content
                        .padding(.horizontal, 24)
                        .padding(.vertical, 16)
                        .frame(maxWidth: 480, minHeight: geometry.size.height)
                        .frame(maxWidth: .infinity)
                        .id(model.route)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background {
            if model.route == .welcome {
                Night()
                Planet()
            } else {
                Color.black.ignoresSafeArea()
            }
        }
        .disabled(model.busy)
        .foregroundStyle(.white)
        .tint(BuddyStyle.pink)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        switch model.route {
        case .welcome:
            WelcomeView(show: model.show)
        case .about:
            AboutView { model.show(.registration) }
        default:
            AccessForm(model: model, onSignedIn: onSignedIn)
        }
    }
}

struct SwitchAccountButton: View {
    let signIn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(signIn ? "Уже есть аккаунт?" : "Нет аккаунта?")
                    .foregroundStyle(BuddyStyle.muted)
                Text(signIn ? "Войти" : "Зарегистрироваться")
                    .foregroundStyle(BuddyStyle.pink)
                    .fontWeight(.bold)
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
