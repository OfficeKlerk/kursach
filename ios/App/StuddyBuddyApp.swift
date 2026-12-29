import APIClient
import DesignSystem
import Domain
import FeatureAuth
import FeatureHome
import FeatureProfile
import FeatureSearch
import Networking
import Persistence
import SwiftUI

@main
struct StuddyBuddyApp: App {
    private let service: (any BuddyService)?
    @State private var model = LaunchModel()

    init() {
        let bundle = Bundle.main
        let address = bundle.object(forInfoDictionaryKey: "API_BASE_URL") as? String ?? ""
        let key = (bundle.bundleIdentifier ?? "StuddyBuddy") + ".access"
        service = APIConfiguration(baseURL: address).map {
            BuddyClient(configuration: $0, store: KeychainSessionStore(service: key))
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let service {
                    root(service)
                } else {
                    AppHeading(title: "Studdy Buddy", subtitle: "Сервер для этой сборки не настроен.")
                }
            }
            .preferredColorScheme(.dark)
            .tint(BuddyStyle.pink)
            .environment(\.locale, Locale(identifier: "ru_RU"))
            .onReceive(NotificationCenter.default.publisher(for: .buddySessionExpired)) { _ in
                model.signedOut("Сессия истекла. Войди ещё раз.")
            }
            .alert("Studdy Buddy", isPresented: Binding(
                get: { model.notice != nil }, set: { if !$0 { model.notice = nil } }
            )) {
                Button("Понятно") { model.notice = nil }
            } message: { Text(model.notice ?? "") }
        }
    }

    @ViewBuilder private func root(_ service: any BuddyService) -> some View {
        switch model.state {
        case .restoring:
            ZStack {
                Night()
                VStack(spacing: 24) { Wordmark(); ProgressView() }
            }
            .task { await model.check { try await service.restore() } }
        case .offline(let reason):
            VStack(spacing: 24) {
                Wordmark()
                Text(reason).multilineTextAlignment(.center)
                Button("Повторить") { model.retry() }.buttonStyle(PillStyle())
            }
            .padding(24).background(Night())
        case .signIn:
            AccessView(service: service, onSignedIn: model.accept)
        case .onboarding(let profile):
            OnboardingView(service: service, profile: profile, onSaved: model.accept,
                           onExit: { model.logout(service) })
                .id(profile.id)
        case .home(let profile):
            MainTabs(service: service, initial: profile, onExit: { model.logout(service) },
                     onPasswordChanged: { model.signedOut("Пароль изменён. Войди с новым паролем.") })
                .id(profile.id)
        case .signingOut:
            ZStack { Night(); ProgressView("Завершаем сеанс…") }
        }
    }
}

@MainActor @Observable
final class LaunchModel {
    enum State: Equatable {
        case restoring, signIn, onboarding(BuddyProfile), home(BuddyProfile), offline(String), signingOut
    }

    private(set) var state = State.restoring
    var notice: String?

    func check(_ restore: () async throws -> BuddyProfile?) async {
        guard state == .restoring else { return }
        do {
            let profile = try await restore()
            guard !Task.isCancelled, state == .restoring else { return }
            if let profile { accept(profile) } else { state = .signIn }
        } catch {
            guard !Task.isCancelled, state == .restoring else { return }
            state = .offline(error.localizedDescription)
        }
    }

    func retry() { state = .restoring }

    func accept(_ profile: BuddyProfile) {
        state = profile.isComplete ? .home(profile) : .onboarding(profile)
    }

    func signedOut(_ message: String? = nil) {
        state = .signIn
        notice = message
    }

    func logout(_ service: any BuddyService) {
        state = .signingOut
        Task {
            do {
                try await service.logout()
                signedOut()
            } catch BuddyError.storage {
                signedOut("Не удалось очистить связку ключей. Проверь доступ к устройству.")
            } catch {
                signedOut("Выход выполнен на устройстве. Сервер не подтвердил завершение сеанса.")
            }
        }
    }
}

private struct MainTabs: View {
    private enum Sheet: String, Identifiable {
        case search, profile, settings
        var id: String { rawValue }
    }

    private let service: any BuddyService
    private let onExit: () -> Void
    private let onPasswordChanged: () -> Void
    @State private var profile: BuddyProfile
    @State private var tab = BuddyTab.home
    @State private var sheet: Sheet?
    @State private var revision = UUID()

    init(service: any BuddyService, initial: BuddyProfile, onExit: @escaping () -> Void,
         onPasswordChanged: @escaping () -> Void) {
        self.service = service
        self.onExit = onExit
        self.onPasswordChanged = onPasswordChanged
        _profile = State(initialValue: initial)
    }

    var body: some View {
        VStack(spacing: 0) {
            destination.id(revision)
            tabBar
        }
        .background(.black)
        .sheet(item: $sheet) { item in
            switch item {
            case .search:
                SearchView(service: service, profile: profile, onSaved: { profile.request = $0 },
                           onMatched: { revision = UUID() })
            case .profile:
                OnboardingView(service: service, profile: profile, editing: true) { saved in
                    profile = saved
                    sheet = nil
                } onExit: { sheet = nil }
            case .settings:
                AccountSettings(service: service, email: profile.email, onLogout: onExit, onChanged: onPasswordChanged)
            }
        }
    }

    @ViewBuilder private var destination: some View {
        switch tab {
        case .home:
            BuddyHome(service: service, profile: profile, onSearch: { sheet = .search },
                      onMatches: { tab = .matches }, onProfile: { tab = .profile })
                .onRequestRefresh { profile.request = $0 }
        case .matches:
            MatchesView(service: service, onSearch: { sheet = .search })
        case .profile:
            OwnProfileView(service: service, profile: profile, onEdit: { sheet = .profile },
                           onSettings: { sheet = .settings }, onSearch: { sheet = .search })
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(BuddyTab.allCases, id: \.self) { item in
                Button { tab = item } label: {
                    VStack(spacing: 5) {
                        Image(systemName: item.icon).font(.system(size: 20, weight: .medium))
                        Text(item.rawValue).font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 55)
                    .foregroundStyle(item == tab ? BuddyStyle.pink : BuddyStyle.muted)
                    .background(item == tab ? BuddyStyle.surface : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == tab ? .isSelected : [])
            }
        }
        .padding(5).background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.13)))
        .frame(maxWidth: 450)
        .padding(.horizontal, 18).padding(.bottom, 6)
    }
}

private enum BuddyTab: String, CaseIterable {
    case matches = "Мэтчи"
    case home = "Главная"
    case profile = "Профиль"

    var icon: String {
        switch self {
        case .matches: "heart.fill"
        case .home: "house.fill"
        case .profile: "person.fill"
        }
    }
}
