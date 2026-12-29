import DesignSystem
import Domain
import SwiftUI

struct AccessForm: View {
    @Bindable var model: AccessModel
    let onSignedIn: (BuddyProfile) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(spacing: 24) {
                heading
                VStack(spacing: 12) { fields }
                if let error = model.error {
                    message(error, color: BuddyStyle.pink)
                } else if let notice = model.notice {
                    message(notice, color: BuddyStyle.green)
                }
                Button(action: submit) {
                    if model.busy {
                        ProgressView().controlSize(.small).accessibilityLabel("Подожди")
                    } else {
                        Text(model.route.actionTitle)
                    }
                }
                .buttonStyle(PillStyle())
                .disabled(!model.canSubmit)
                if model.route == .confirmEmail || model.route == .resetCode {
                    resend
                }
            }
            Spacer(minLength: 24)
            if model.route == .resumeProfile {
                Button("Выйти из аккаунта") {
                    Task { await model.abandonSession() }
                }
                .buttonStyle(.plain)
                .foregroundStyle(BuddyStyle.pink)
                .frame(minHeight: 44)
            } else if model.route == .signIn || model.route == .registration {
                SwitchAccountButton(signIn: model.route == .registration) {
                    model.show(model.route == .registration ? .signIn : .registration)
                }
            }
        }
        .onSubmit(submit)
        .onChange(of: model.email) { model.clearMessages() }
        .onChange(of: model.name) { model.clearMessages() }
        .onChange(of: model.password) { model.clearMessages() }
        .onChange(of: model.confirmation) { model.clearMessages() }
        .onChange(of: model.code) {
            if !model.code.isEmpty || model.error != nil { model.clearMessages() }
        }
        .onChange(of: model.consent) { model.clearMessages() }
    }

    private func submit() {
        Task {
            if let profile = await model.submit() {
                onSignedIn(profile)
            }
        }
    }

    private var heading: some View {
        VStack(spacing: 16) {
            Text(model.route.title)
                .font(BuddyStyle.title(31))
                .foregroundStyle(BuddyStyle.pink)
                .accessibilityAddTraits(.isHeader)
            if let detail = model.route.details(address: model.address) {
                Text(detail)
                    .foregroundStyle(BuddyStyle.muted)
                    .lineSpacing(3)
            }
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder private var fields: some View {
        switch model.route {
        case .signIn:
            email
            AccessField(kind: .password, text: $model.password, hint: passwordHint)
            Button("Забыли пароль?") { model.show(.passwordRecovery) }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(BuddyStyle.pink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
        case .registration:
            AccessField(kind: .name, text: $model.name)
            email
            passwordPair
            consent
        case .passwordRecovery:
            email
        case .confirmEmail, .resetCode:
            AccessField(kind: .code, text: $model.code)
        case .newPassword:
            passwordPair
        case .about, .welcome, .resumeProfile:
            EmptyView()
        }
    }

    private var email: some View {
        let hint = model.email.isEmpty || model.validEmail ? nil : "Проверь адрес почты, например name@example.com."
        return AccessField(kind: .email, text: $model.email, hint: hint)
    }

    private var passwordHint: String? {
        model.validPassword || model.password.isEmpty ? nil : "Введи от 8 до 128 символов."
    }

    @ViewBuilder private var passwordPair: some View {
        let mismatch = !model.confirmation.isEmpty && model.confirmation != model.password
        AccessField(kind: .newPassword, text: $model.password,
                    hint: model.password.isEmpty ? "От 8 до 128 символов." : passwordHint)
        AccessField(kind: .confirmation, text: $model.confirmation, hint: mismatch ? "Пароли не совпадают." : nil)
    }

    private var consent: some View {
        Button {
            model.consent.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: model.consent ? "checkmark.square.fill" : "square")
                    .font(.title2)
                    .foregroundStyle(model.consent ? BuddyStyle.green : BuddyStyle.muted)
                Text("Даю согласие на обработку персональных данных")
                    .font(.footnote)
                    .foregroundStyle(BuddyStyle.muted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(model.consent ? "Да" : "Нет")
    }

    private var resend: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(ceil(model.resendAfter.timeIntervalSince(context.date))))
            Button {
                Task { await model.resend() }
            } label: {
                Text(seconds > 0 ? "Отправить код повторно через \(seconds) с" : "Отправить код повторно")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(seconds > 0 ? BuddyStyle.muted : BuddyStyle.pink)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .disabled(seconds > 0)
        }
    }

    private func message(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
    }
}

private extension AuthRoute {
    var title: String {
        switch self {
        case .resumeProfile: "Загрузка профиля"
        case .signIn: "С возвращением!"
        case .registration: "Создание\nаккаунта"
        case .passwordRecovery: "Восстановление\nпароля"
        case .confirmEmail, .resetCode: "Введи код"
        case .newPassword: "Новый пароль"
        case .welcome, .about: ""
        }
    }

    var actionTitle: String {
        switch self {
        case .resumeProfile: "Повторить"
        case .signIn: "Войти"
        case .registration: "Зарегистрироваться"
        case .passwordRecovery: "Отправить код"
        case .confirmEmail: "Подтвердить почту"
        case .resetCode: "Продолжить"
        case .newPassword: "Сохранить пароль"
        case .welcome, .about: ""
        }
    }

    func details(address: String) -> String? {
        switch self {
        case .resumeProfile: address
        case .passwordRecovery: "Введи почту, которую указал при регистрации."
        case .confirmEmail: "Отправили шестизначный код на \(address). Он действует 10 минут."
        case .resetCode: "Если аккаунт есть, на \(address) придёт код из шести цифр. Он действует 10 минут."
        default: nil
        }
    }
}
