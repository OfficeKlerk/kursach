import DesignSystem
import Domain
import SwiftUI

@MainActor
public struct MatchesView: View {
    private let service: any BuddyService
    private let onSearch: () -> Void
    @State private var matches = MatchList()

    public init(service: any BuddyService, onSearch: @escaping () -> Void) {
        self.service = service
        self.onSearch = onSearch
    }

    public var body: some View {
        HomeScroll {
            HStack {
                Wordmark(size: 23)
                Spacer()
                Button {
                    Task { await matches.load(using: service) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(BuddyStyle.pink)
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(matches.loading)
                .accessibilityLabel("Обновить мэтчи")
            }
            MatchSection(service: service, matches: matches, onSearch: onSearch)
        }
        .task { await matches.load(using: service) }
        .refreshable { await matches.load(using: service) }
    }
}

struct MatchSection: View {
    let service: any BuddyService
    let matches: MatchList
    let onSearch: () -> Void
    var showAll: (() -> Void)?

    @State private var selected: BuddyProfile?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            HStack {
                HomeHeading(title: showAll == nil ? "Мои мэтчи" : "Мэтчи")
                Spacer()
                if let showAll {
                    Button(action: showAll) {
                        Label("Все", systemImage: "chevron.right")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.bold())
                            .foregroundStyle(BuddyStyle.pink)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Все мэтчи")
                }
            }
            if let error = matches.error {
                failure(error)
            } else if let profiles = matches.profiles {
                if profiles.isEmpty {
                    emptyState
                } else {
                    ForEach(profiles.prefix(showAll == nil ? profiles.count : 2)) { profile in
                        Button {
                            selected = profile
                        } label: {
                            MatchRow(service: service, profile: profile)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Открыть анкету")
                    }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .accessibilityLabel("Загружаем мэтчи")
            }
        }
        .sheet(item: $selected) { profile in
            MatchDetails(service: service, profile: profile)
        }
    }

    private func failure(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(text).font(.subheadline)
            Button("Попробовать ещё раз") {
                Task { await matches.load(using: service) }
            }
            .buttonStyle(PillStyle(BuddyStyle.pink))
        }
        .homeCard()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showAll == nil {
                Image(systemName: "heart")
                    .font(.title2.bold())
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 50)
                    .background(BuddyStyle.pink, in: Circle())
                    .accessibilityHidden(true)
            }
            Text("Пока нет мэтчей").font(.title3.bold())
            Text("Когда вы с бадди выберете друг друга, здесь появятся анкета и контакты.")
                .foregroundStyle(BuddyStyle.muted)
            if showAll == nil {
                Button("Найти бадди", action: onSearch)
                    .buttonStyle(PillStyle(BuddyStyle.pink))
            }
        }
        .homeCard()
    }
}

private struct MatchRow: View {
    let service: any BuddyService
    let profile: BuddyProfile

    var body: some View {
        HStack(spacing: 14) {
            BuddyAvatar(service: service, profile: profile, size: 54)
            VStack(alignment: .leading, spacing: 7) {
                Text(profile.nameWithAge).font(.headline).lineLimit(2)
                if !profile.institution.isEmpty {
                    Text(profile.institution)
                        .font(.subheadline)
                        .foregroundStyle(BuddyStyle.muted)
                        .lineLimit(1)
                }
                if let request = profile.request {
                    Badge(label: request.subject).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .foregroundStyle(BuddyStyle.muted)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .homeCard()
        .contentShape(RoundedRectangle(cornerRadius: 24))
    }
}
