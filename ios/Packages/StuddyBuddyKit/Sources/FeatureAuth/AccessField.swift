import DesignSystem
import SwiftUI

struct AccessField: View {
    enum Kind {
        case name, email, password, newPassword, confirmation, code

        var label: String {
            switch self {
            case .name: "Имя"
            case .email: "Электронная почта"
            case .password: "Пароль"
            case .newPassword: "Новый пароль"
            case .confirmation: "Повтори пароль"
            case .code: "Код из письма"
            }
        }

        var icon: String {
            switch self {
            case .name: "person"
            case .email: "envelope"
            case .code: "number"
            case .password, .newPassword, .confirmation: "lock"
            }
        }

        var isSecret: Bool { self == .password || self == .newPassword || self == .confirmation }
    }

    let kind: Kind
    @Binding var text: String
    var hint: String?
    @State private var revealed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: kind.icon)
                    .foregroundStyle(BuddyStyle.muted)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                input
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .accessibilityLabel(kind.label)
                    .frame(minHeight: 44)
                if kind.isSecret {
                    Button {
                        revealed.toggle()
                    } label: {
                        Image(systemName: revealed ? "eye.slash" : "eye")
                            .foregroundStyle(BuddyStyle.muted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(revealed ? "Скрыть пароль" : "Показать пароль")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, kind.isSecret ? 4 : 16)
            .frame(minHeight: 52)
            .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 14).stroke(BuddyStyle.pink)
                }
            }
            if let hint {
                Text(hint).font(.footnote).foregroundStyle(BuddyStyle.muted)
            }
        }
    }

    @ViewBuilder private var input: some View {
        switch kind {
        case .name:
            TextField(kind.label, text: $text)
                #if os(iOS)
                .textInputAutocapitalization(.words)
                .textContentType(.givenName)
                #endif
        case .email:
            TextField(kind.label, text: $text)
                #if os(iOS)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .textContentType(.emailAddress)
                #endif
        case .code:
            TextField(kind.label, text: $text)
                .monospacedDigit()
                .onChange(of: text) { _, value in
                    text = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
                }
                #if os(iOS)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                #endif
        case .password, .newPassword, .confirmation:
            Group {
                if revealed {
                    TextField(kind.label, text: $text)
                } else {
                    SecureField(kind.label, text: $text)
                }
            }
            #if os(iOS)
            .textInputAutocapitalization(.never)
            .textContentType(kind == .password ? .password : .newPassword)
            #endif
        }
    }
}
