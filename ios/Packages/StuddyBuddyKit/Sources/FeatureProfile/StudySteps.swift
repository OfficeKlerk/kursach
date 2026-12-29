import DesignSystem
import Domain
import SwiftUI

struct EducationStep: View {
    let service: any BuddyService
    @Binding var draft: BuddyProfile
    @State private var suggestions: [String] = []

    private var school: Bool { draft.educationLevel == "school" }

    var body: some View {
        Options(title: "Уровень образования",
                choices: [("school", "Школа"), ("bachelor", "Бакалавр"), ("master", "Магистратура")],
                selection: $draft.educationLevel)
            .onChange(of: draft.educationLevel) { _, level in
                draft.course = nil
                if level == "school" { draft.direction = "" }
            }
        Field("Место учёбы", "Введи название школы или вуза", $draft.institution)
        if !draft.educationLevel.isEmpty { coursePicker }
        if !school {
            Field("Направление обучения", "Укажи свою специальность", $draft.direction)
                .task { suggestions = (try? await service.catalog(.directions)) ?? [] }
            if !suggestions.isEmpty {
                Menu {
                    ForEach(suggestions, id: \.self) { name in
                        Button(name) { draft.direction = name }
                    }
                } label: { Label("Выбрать направление", systemImage: "list.bullet") }
            }
        }
        Field("Должность · необязательно", "Кем ты работаешь?", $draft.jobTitle)
        Field("Место работы · необязательно", "Название компании", $draft.employer)
    }

    private var coursePicker: some View {
        let options = school ? [9, 10, 11] : (draft.educationLevel == "master" ? [1, 2] : [1, 2, 3, 4])
        return VStack(alignment: .leading, spacing: 9) {
            Text(school ? "Класс" : "Курс").font(.subheadline.bold())
            ChipFlow {
                ForEach(options, id: \.self) { number in
                    Button { draft.course = draft.course == number ? nil : number } label: {
                        Chip(label: String(number), active: draft.course == number)
                    }.buttonStyle(.plain)
                }
                Menu {
                    ForEach((1...(school ? 11 : 8)).filter { !options.contains($0) }, id: \.self) { number in
                        Button(String(number)) { draft.course = number }
                    }
                    Button("Не указывать") { draft.course = nil }
                } label: {
                    let other = draft.course.flatMap { options.contains($0) ? nil : String($0) }
                    Chip(label: other ?? "Другое", active: other != nil)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct AboutStep: View {
    let service: any BuddyService
    @Binding var draft: BuddyProfile

    var body: some View {
        TagEditor(service: service, category: .interests, values: $draft.interests)
        VStack(alignment: .leading, spacing: 10) {
            Text("Три слова о себе · необязательно").font(.subheadline.bold())
            ForEach(0..<3, id: \.self) { index in
                HStack {
                    Text("\(index + 1)").font(BuddyStyle.title(15)).foregroundStyle(BuddyStyle.pink)
                    Field("", ["Первое слово", "Второе слово", "Третье слово"][index], trait(index))
                }
            }
        }
        Field("Кратко о себе", "Расскажи, как тебе нравится учиться", $draft.about, lines: 4)
        Options(title: "Формат занятий", choices: [("online", "Онлайн"), ("offline", "Очно"), ("both", "Любой")],
                selection: $draft.format)
        Field("Кампус · необязательно", "Город или кампус", $draft.campus)
        Field("Удобное время · необязательно", "Например, вечером в будни", $draft.availability)
        VStack(alignment: .leading, spacing: 9) {
            Field("Telegram · необязательно", "@username", $draft.telegram)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            Text("Напарник увидит твой Telegram только после взаимного мэтча.")
                .font(.footnote).foregroundStyle(BuddyStyle.muted)
        }
    }

    private func trait(_ index: Int) -> Binding<String> {
        Binding {
            draft.traits.indices.contains(index) ? draft.traits[index] : ""
        } set: { value in
            while draft.traits.count <= index { draft.traits.append("") }
            draft.traits[index] = value
        }
    }
}

struct TagEditor: View {
    let service: any BuddyService
    let category: CatalogKind
    @Binding var values: [String]
    @State private var adding = false
    @State private var suggestions: [String] = []
    @State private var custom = ""

    private var skills: Bool { category == .skills }
    private var title: String { skills ? "Навыки" : "Интересы и хобби" }
    private var defaults: [String] {
        skills ? ["Матанализ", "Python", "Английский", "UX-дизайн", "Экономика", "Физика", "Линейная алгебра", "SQL"]
            : ["Музыка", "Кино", "Спорт", "Игры", "Готовка", "Книги", "Программирование", "Искусство"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(title).font(.headline)
            choices(values + defaults.filter { !values.contains($0) })
            Button { adding = true } label: {
                Label(skills ? "Добавить навыки" : "Добавить интересы", systemImage: "plus")
                    .font(.subheadline.bold()).padding(.vertical, 7)
            }.disabled(values.count >= 50)
        }
        .sheet(isPresented: $adding) { picker }
    }

    private func choices(_ tags: [String]) -> some View {
        ChipFlow {
            ForEach(tags, id: \.self) { name in
                let selected = values.firstIndex { $0.caseInsensitiveCompare(name) == .orderedSame }
                Button {
                    if let selected {
                        values.remove(at: selected)
                    } else { values.append(name) }
                } label: { Chip(label: name, active: selected != nil) }
                    .buttonStyle(.plain).disabled(selected == nil && values.count >= 50)
            }
        }
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(BuddyStyle.title(22)).foregroundStyle(BuddyStyle.pink)
            HStack {
                Field("", "Свой вариант", $custom)
                Button(action: addCustom) {
                    Image(systemName: "plus.circle.fill").font(.title)
                }.disabled(!canAdd).accessibilityLabel("Добавить")
            }
            ScrollView { choices(values + suggestions.filter { !values.contains($0) }) }
            Button("Готово") {
                if canAdd { addCustom() }
                adding = false
            }.buttonStyle(PillStyle(BuddyStyle.pink)).disabled(!trimmed.isEmpty && !canAdd)
        }
        .padding(22).background(Night()).tint(BuddyStyle.pink).preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .task { suggestions = (try? await service.catalog(category)) ?? defaults }
        .onDisappear { custom = "" }
    }

    private var trimmed: String { custom.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool {
        !trimmed.isEmpty && trimmed.utf16.count <= 100 && values.count < 50
            && !values.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    private func addCustom() {
        guard canAdd else { return }
        values.append(trimmed)
        custom = ""
    }
}
