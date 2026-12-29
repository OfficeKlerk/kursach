import DesignSystem
import Domain
import SwiftUI

@MainActor
public struct SearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: SearchModel
    @State private var filtering = false

    public init(service: any BuddyService, profile: BuddyProfile,
                onSaved: @escaping (StudyRequest) -> Void, onMatched: @escaping () -> Void) {
        _model = State(initialValue: SearchModel(service: service, profile: profile, onSaved: onSaved,
                                                onMatched: onMatched))
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                if model.screen == .results, model.interestSent {
                    Label("Интерес отправлен. Контакты откроются после мэтча.", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(BuddyStyle.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 22)
                }
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 16)
            }
            .id(model.screen)
            .id(model.candidate?.id)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            if model.action != nil {
                ProgressView().frame(height: 76).accessibilityLabel("Подождите")
            } else {
                actions.padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .background { Night() }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .tint(BuddyStyle.pink)
        .disabled(model.action != nil)
        .interactiveDismissDisabled(model.action != nil)
        .task(id: model.action) { await model.run() }
        .sheet(isPresented: $filtering) {
            FilterSheet(service: model.service, exchange: model.isExchange, values: model.filters) {
                model.action = .apply($0)
            }
        }
        .alert("Не получилось", isPresented: Binding(
            get: { model.problem != nil }, set: { if !$0 { model.problem = nil } }
        )) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
    }

    private var header: some View {
        HStack {
            BuddyBack { model.back { dismiss() } }
            Spacer()
            if model.screen == .form {
                Button("Сменить режим") { model.screen = .modes }
                    .buttonStyle(.plain)
                    .font(.subheadline.bold()).foregroundStyle(BuddyStyle.pink)
                    .frame(minHeight: 44)
            }
            if model.screen == .results {
                Button {
                    filtering = true
                } label: {
                    Label("Фильтры", systemImage: "slider.horizontal.3")
                        .foregroundStyle(model.filters == SearchFilters() ? .white : BuddyStyle.pink)
                        .font(.subheadline.bold())
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 22)
        .padding(.top, 8)
    }

    @ViewBuilder private var content: some View {
        switch model.screen {
        case .modes:
            ModeCards(select: model.select)
        case .form:
            RequestForm(model: model)
        case .preview:
            VStack(alignment: .leading, spacing: 22) {
                SearchHeading("Твоя заявка")
                RequestCard(request: model.request)
                Button("Изменить заявку") { model.screen = .form }
                    .buttonStyle(.plain)
                    .foregroundStyle(BuddyStyle.pink)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        case .results:
            if let candidate = model.candidate {
                CandidateCard(service: model.service, profile: candidate)
                    .id(candidate.id)
            } else {
                EmptyResults(hasMore: model.hasMore)
            }
        case .match:
            if let match = model.match {
                MatchCard(service: model.service, profile: match)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.screen {
        case .modes: EmptyView()
        case .form:
            Button("Посмотреть заявку", action: model.preview).buttonStyle(PillStyle(BuddyStyle.pink))
        case .preview:
            Button("Найти напарника") { model.action = .search }.buttonStyle(PillStyle(BuddyStyle.pink))
        case .results:
            if model.candidate != nil {
                HStack(spacing: 12) {
                    Button { model.action = .choose(.skipped) } label: {
                        Image(systemName: "xmark").font(.title2.bold())
                            .frame(width: 56, height: 56)
                            .background(BuddyStyle.surface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Пропустить")
                    Button { model.action = .choose(.interested) } label: {
                        Label("Интересно", systemImage: "heart.fill")
                    }
                    .buttonStyle(PillStyle(BuddyStyle.pink))
                }
            } else if model.hasMore {
                Button("Загрузить ещё") { model.action = .nextPage }.buttonStyle(PillStyle(BuddyStyle.pink))
            } else {
                Button("Изменить фильтры") { filtering = true }.buttonStyle(PillStyle(BuddyStyle.pink))
            }
        case .match:
            Button("Продолжить поиск", action: model.continueSearch).buttonStyle(PillStyle(BuddyStyle.pink))
        }
    }
}

struct SearchHeading: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(BuddyStyle.title(22))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct ModeCards: View {
    let select: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SearchHeading("Как хочешь учиться?").padding(.bottom, 12)
            card("Учиться вместе", "Найди того, кто изучает ту же тему.",
                 icon: "person.2.fill", color: BuddyStyle.pink, exchange: false)
            card("Обмен знаниями", "Помоги с одним предметом и получи помощь с другим.",
                 icon: "arrow.left.arrow.right", color: BuddyStyle.green, exchange: true)
        }
    }

    private func card(_ title: String, _ detail: String, icon: String, color: Color, exchange: Bool) -> some View {
        Button {
            select(exchange)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: icon)
                        .font(.title2.bold())
                        .foregroundStyle(.black)
                        .frame(width: 52, height: 52)
                        .background(color, in: Circle())
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.title3.bold())
                }
                .accessibilityHidden(true)
                Text(title).font(BuddyStyle.title(19))
                Text(detail).font(.subheadline).foregroundStyle(BuddyStyle.muted)
            }
            .multilineTextAlignment(.leading)
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 28))
            .contentShape(RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(.plain)
    }
}
