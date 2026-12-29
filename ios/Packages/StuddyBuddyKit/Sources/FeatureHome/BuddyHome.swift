import DesignSystem
import Domain
import SwiftUI

@MainActor
public struct BuddyHome: View {
    private let service: any BuddyService
    private let profile: BuddyProfile
    private let onSearch: () -> Void
    private let onMatches: () -> Void
    private let onProfile: () -> Void
    private var updateRequest: ((StudyRequest?) -> Void)?

    @State private var matches = MatchList()
    @State private var request: StudyRequest?
    @State private var requestError: String?

    public init(service: any BuddyService, profile: BuddyProfile, onSearch: @escaping () -> Void,
                onMatches: @escaping () -> Void, onProfile: @escaping () -> Void) {
        self.service = service
        self.profile = profile
        self.onSearch = onSearch
        self.onMatches = onMatches
        self.onProfile = onProfile
        _request = State(initialValue: profile.request)
    }

    public func onRequestRefresh(_ action: @escaping (StudyRequest?) -> Void) -> Self {
        var home = self
        home.updateRequest = action
        return home
    }

    public var body: some View {
        HomeScroll {
            HStack {
                Wordmark(size: 23)
                Spacer()
                Button(action: onProfile) {
                    BuddyAvatar(service: service, profile: profile, size: 46)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Открыть профиль")
            }
            Text("Привет, \(profile.displayName)!")
                .font(BuddyStyle.title(26))
                .foregroundStyle(BuddyStyle.pink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) {
                HomeHeading(title: "Твоя заявка")
                requestCard
                if let requestError {
                    Text(requestError)
                        .font(.footnote)
                        .foregroundStyle(BuddyStyle.pink)
                }
            }
            MatchSection(service: service, matches: matches, onSearch: onSearch, showAll: onMatches)
        }
        .onChange(of: profile.request) { _, updated in
            request = updated
            requestError = nil
        }
        .task(id: profile.id) { await matches.load(using: service) }
        .refreshable { await reload() }
    }

    private var requestCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let request {
                RequestSummary(request: request, preview: true)
                Button(action: onSearch) {
                    Label("Открыть заявку", systemImage: "arrow.up.right")
                }
                .buttonStyle(PillStyle(BuddyStyle.pink))
                .accessibilityHint("Измени заявку или начни подбор бадди")
            } else {
                Image(systemName: "person.2.fill")
                    .font(.title2)
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 50)
                    .background(BuddyStyle.green, in: Circle())
                    .accessibilityHidden(true)
                Text("С кем хочешь учиться?")
                    .font(.title3.bold())
                Text("Выбери предмет и расскажи, в чём нужна помощь. Так мы подберём подходящих бадди.")
                    .foregroundStyle(BuddyStyle.muted)
                Button("Создать заявку", action: onSearch)
                    .buttonStyle(PillStyle(BuddyStyle.green))
            }
        }
        .homeCard()
    }

    private func reload() async {
        async let updateMatches: Void = matches.load(using: service)
        let previous = request
        do {
            let updated = try await service.currentRequest()
            try Task.checkCancellation()
            if request == previous {
                request = updated
                updateRequest?(updated)
                requestError = nil
            }
        } catch is CancellationError {
            return
        } catch {
            requestError = "Не удалось обновить заявку. Потяни экран вниз, чтобы попробовать ещё раз."
        }
        await updateMatches
    }
}
