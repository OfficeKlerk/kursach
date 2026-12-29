import DesignSystem
import Domain
import SwiftUI

struct RequestForm: View {
    @Bindable var model: SearchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SearchHeading(model.isExchange ? "Обмен знаниями" : "Учиться вместе")
            CatalogField(service: model.service, title: model.isExchange ? "Хочу разобраться в" : "Предмет",
                         category: .subjects, value: $model.request.subject)
            RequestText(title: model.isExchange ? "Моя задача" : "Что хочешь разобрать?",
                        placeholder: "Опиши, что вызывает вопросы", text: $model.request.taskDescription)
            if model.isExchange {
                CatalogField(service: model.service, title: "Могу помочь с", category: .subjects,
                             value: $model.request.offeredSubject)
                RequestText(title: "Что могу объяснить", placeholder: "Поделись тем, в чём разбираешься",
                            text: $model.request.offeredDescription)
            } else {
                RequestText(title: "Тема · необязательно", placeholder: "Например, интегралы",
                            text: $model.request.topic, limit: 200, minimumLines: 1)
            }
            RequestText(title: model.isExchange ? "Пожелания" : "Пожелания · необязательно",
                        placeholder: "Когда и как удобно заниматься", text: $model.request.wishes,
                        limit: 1000, minimumLines: 2)
        }
    }
}

struct RequestText: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var limit = 2000
    var minimumLines = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer(minLength: 4)
                if text.utf16.count > limit {
                    Text("\(text.utf16.count)/\(limit)").font(.caption).foregroundStyle(BuddyStyle.pink)
                }
            }
            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(minimumLines...7)
                .accessibilityLabel(title)
                .searchSurface()
        }
    }
}

extension View {
    func searchSurface() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct CatalogField: View {
    let service: any BuddyService
    let title: String
    let category: CatalogKind
    @Binding var value: String
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline)
            Button {
                choosing = true
            } label: {
                HStack {
                    Text(value.isEmpty ? "Выбери или введи свой вариант" : value)
                        .foregroundStyle(value.isEmpty ? BuddyStyle.muted : .white)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.down").font(.subheadline)
                }
                .searchSurface()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(value.isEmpty ? "Не выбрано" : value)
            .sheet(isPresented: $choosing) {
                CatalogSheet(service: service, title: title, category: category, value: $value)
            }
        }
    }
}

private struct CatalogSheet: View {
    let service: any BuddyService
    let title: String
    let category: CatalogKind
    @Binding var value: String
    @Environment(\.dismiss) private var dismiss
    @State private var items: [String] = []
    @State private var query = ""
    @State private var loading = true
    @State private var error: String?
    @State private var attempt = 0

    private var results: [String] {
        let term = query.trimmed
        return items.filter { term.isEmpty || $0.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                BuddyBack { dismiss() }
                SearchHeading(title)
                Spacer()
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(BuddyStyle.muted)
                TextField("Поиск", text: $query).textFieldStyle(.plain)
            }
            .searchSurface()
            if !query.trimmed.isEmpty, !items.contains(query.trimmed) {
                Button("Использовать «\(query.trimmed)»") { select(query.trimmed) }
                    .buttonStyle(.plain)
                    .foregroundStyle(BuddyStyle.pink)
                    .disabled(query.trimmed.utf16.count > 120)
                    .lineLimit(2)
                    .frame(minHeight: 44)
                if query.trimmed.utf16.count > 120 {
                    Text("До 120 символов").font(.caption).foregroundStyle(BuddyStyle.pink)
                }
            }
            if loading { ProgressView() }
            if let error {
                Text(error).font(.subheadline)
                Button("Повторить") { attempt += 1 }.buttonStyle(PillStyle())
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !value.isEmpty {
                        Button("Очистить выбор") { select("") }
                            .buttonStyle(.plain).foregroundStyle(BuddyStyle.pink).frame(minHeight: 48)
                    }
                    ForEach(results, id: \.self) { item in
                        Button {
                            select(item)
                        } label: {
                            HStack {
                                Text(item)
                                Spacer()
                                if item == value { Image(systemName: "checkmark").foregroundStyle(BuddyStyle.pink) }
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(22)
        .background { Night() }
        .foregroundStyle(.white)
        .tint(BuddyStyle.pink)
        .preferredColorScheme(.dark)
        .task(id: attempt) {
            loading = true
            error = nil
            defer { loading = false }
            do {
                items = try await service.catalog(category)
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func select(_ item: String) {
        value = item
        dismiss()
    }
}
