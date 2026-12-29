import DesignSystem
import Domain
import SwiftUI

public struct AccountSettings: View {
    private let service: any BuddyService
    private let email: String
    private let onLogout: () -> Void
    private let onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var replacement = ""
    @State private var confirmation = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var confirmLogout = false

    public init(service: any BuddyService, email: String, onLogout: @escaping () -> Void,
                onChanged: @escaping () -> Void) {
        self.service = service
        self.email = email
        self.onLogout = onLogout
        self.onChanged = onChanged
    }

    public var body: some View {
        VStack {
            HStack {
                BuddyBack { dismiss() }
                Text("Настройки").font(BuddyStyle.title(21))
                Spacer()
            }.padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(email, systemImage: "envelope").foregroundStyle(BuddyStyle.muted)
                    SectionName(title: "Смена пароля").padding(.top, 10)
                    secret("Текущий пароль", $password)
                    secret("Новый пароль", $replacement)
                    secret("Повтори новый пароль", $confirmation)
                    Text("От 8 до 128 символов. После смены пароля войди заново на всех устройствах.")
                        .font(.footnote).foregroundStyle(BuddyStyle.muted)
                    if !confirmation.isEmpty && replacement != confirmation {
                        Text("Пароли не совпадают.").foregroundStyle(BuddyStyle.pink)
                    }
                    if let problem { Text(problem).foregroundStyle(BuddyStyle.pink) }
                    Button(busy ? "Сохраняем…" : "Сохранить пароль", action: save)
                        .buttonStyle(PillStyle()).disabled(!valid)
                    Button("Выйти из аккаунта") { confirmLogout = true }
                        .buttonStyle(PillStyle(BuddyStyle.pink)).padding(.top, 14)
                }.padding(22)
            }
        }
        .background(Night()).foregroundStyle(.white).tint(BuddyStyle.pink)
        .disabled(busy).interactiveDismissDisabled(busy)
        .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Выйти", role: .destructive, action: onLogout)
            Button("Отмена", role: .cancel) {}
        }
    }

    private func secret(_ hint: String, _ value: Binding<String>) -> some View {
        SecureField(hint, text: value)
            .textFieldStyle(.plain)
            .padding(16).background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 14))
            .onChange(of: value.wrappedValue) { problem = nil }
    }

    private var valid: Bool {
        !password.isEmpty && (8...128).contains(replacement.utf16.count)
            && !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && replacement == confirmation
    }

    private func save() {
        guard valid, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await service.changePassword(password: password, newPassword: replacement)
                onChanged()
            } catch { problem = error.localizedDescription }
        }
    }
}
