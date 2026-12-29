import DesignSystem
import Domain
import SwiftUI

enum ProfileStep: Int, CaseIterable {
    case personal = 1, education, achievements, about

    var title: String {
        switch self {
        case .personal: "Давай начнём!"
        case .education: "Учёба и карьера"
        case .achievements: "Навыки и достижения"
        case .about: "О тебе"
        }
    }

    func error(in input: BuddyProfile) -> String? {
        switch self {
        case .personal:
            if !BirthdayRules.accepts(input.birthDate) { return "Проверь дату рождения." }
            let name = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty || name.utf16.count > 100 { return "Укажи имя длиной до 100 символов." }
        case .education:
            let place = input.institution.trimmingCharacters(in: .whitespacesAndNewlines)
            if place.isEmpty || place.utf16.count > 200 { return "Укажи место учёбы длиной до 200 символов." }
            if [input.direction, input.employer, input.jobTitle].contains(where: { $0.utf16.count > 200 }) {
                return "Сократи поля учёбы и работы до 200 символов каждое."
            }
        case .achievements:
            if input.achievements.count > 30 { return "Можно добавить до 30 достижений." }
        case .about:
            return Self.aboutError(input)
        }
        return nil
    }

    private static func aboutError(_ input: BuddyProfile) -> String? {
        let contact = input.telegram.trimmingCharacters(in: .whitespacesAndNewlines)
        if !contact.isEmpty && contact.range(of: "^@?[a-zA-Z0-9_]{3,32}$", options: .regularExpression) == nil {
            return "Укажи имя пользователя Telegram без ссылки."
        }
        if input.traits.contains(where: { $0.utf16.count > 100 }) {
            return "Сократи каждое качество до 100 символов."
        }
        if input.about.utf16.count > 2000 { return "Сократи рассказ о себе до 2000 символов." }
        if input.campus.utf16.count > 150 { return "Сократи название кампуса до 150 символов." }
        if input.availability.utf16.count > 300 { return "Сократи расписание до 300 символов." }
        return nil
    }
}

public struct OnboardingView: View {
    private let service: any BuddyService
    private let editing: Bool
    private let onSaved: (BuddyProfile) -> Void
    private let onExit: () -> Void
    @State private var draft: BuddyProfile
    @State private var step = ProfileStep.personal
    @State private var busy = false
    @State private var problem: String?
    @State private var confirmExit = false

    public init(service: any BuddyService, profile: BuddyProfile, editing: Bool = false,
                onSaved: @escaping (BuddyProfile) -> Void, onExit: @escaping () -> Void) {
        self.service = service
        self.editing = editing
        self.onSaved = onSaved
        self.onExit = onExit
        _draft = State(initialValue: profile)
    }

    public var body: some View {
        VStack(spacing: 8) {
            progress
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top) {
                        Star().fill(BuddyStyle.yellow).frame(width: 24, height: 24)
                        Text(editing && step == .personal ? "Личные данные" : step.title)
                            .font(BuddyStyle.title(23)).accessibilityAddTraits(.isHeader)
                    }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
            .id(step)
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(Night()).foregroundStyle(.white).tint(BuddyStyle.pink)
        .disabled(busy)
        .interactiveDismissDisabled()
        .confirmationDialog(editing ? "Отменить изменения?" : "Выйти из аккаунта?",
                            isPresented: $confirmExit, titleVisibility: .visible) {
            Button(editing ? "Отменить изменения" : "Выйти", role: .destructive, action: onExit)
            Button("Продолжить заполнение", role: .cancel) {}
        } message: { Text("Несохранённые данные анкеты будут потеряны.") }
    }

    private var progress: some View {
        HStack(spacing: 7) {
            BuddyBack {
                if let previous = ProfileStep(rawValue: step.rawValue - 1) {
                    move(to: previous)
                } else { confirmExit = true }
            }
            ForEach(ProfileStep.allCases, id: \.self) { part in
                Capsule().fill(part.rawValue <= step.rawValue ? BuddyStyle.pink : BuddyStyle.surface)
                    .frame(height: 5)
            }
            Text("\(step.rawValue)/4").font(.subheadline.monospacedDigit()).padding(.leading, 7)
                .accessibilityLabel("Шаг \(step.rawValue) из 4")
        }
        .padding(.leading, 8).padding(.trailing, 22).padding(.top, 8)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .personal: PersonalStep(service: service, draft: $draft, busy: $busy, problem: $problem)
        case .education: EducationStep(service: service, draft: $draft)
        case .achievements: AchievementStep(service: service, draft: $draft, busy: $busy, problem: $problem)
        case .about: AboutStep(service: service, draft: $draft)
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let problem { Text(problem).font(.footnote).foregroundStyle(BuddyStyle.pink) }
            if busy { ProgressView() }
            if editing && step != .about { Button("Сохранить изменения", action: save).padding(.vertical, 6) }
            Button(step != .about ? "Далее" : (editing ? "Сохранить" : "Завершить")) {
                if let issue = step.error(in: draft) {
                    problem = issue
                } else if let next = ProfileStep(rawValue: step.rawValue + 1) {
                    move(to: next)
                } else { save() }
            }.buttonStyle(PillStyle())
        }
        .padding(.horizontal, 22).padding(.bottom, 14)
    }

    private func move(to next: ProfileStep) {
        problem = nil
        step = next
    }

    private func save() {
        for part in ProfileStep.allCases {
            if let issue = part.error(in: draft) {
                step = part
                problem = issue
                return
            }
        }
        problem = nil
        busy = true
        var result = draft
        result.traits = draft.traits.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        Task {
            defer { busy = false }
            do {
                onSaved(try await service.saveProfile(result))
            } catch { problem = error.localizedDescription }
        }
    }
}
