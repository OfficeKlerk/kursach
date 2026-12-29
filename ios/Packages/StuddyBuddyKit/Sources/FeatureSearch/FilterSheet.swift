import DesignSystem
import Domain
import SwiftUI

struct FilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let service: any BuddyService
    let exchange: Bool
    @State var values: SearchFilters
    let apply: (SearchFilters) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BuddyBack { dismiss() }
                SearchHeading("Фильтры")
                Spacer()
                Button("Сбросить") { values = SearchFilters() }
                    .buttonStyle(.plain)
                    .foregroundStyle(BuddyStyle.pink)
                    .frame(minHeight: 44)
            }
            .padding(.leading, 8)
            .padding(.trailing, 22)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CatalogField(service: service, title: "Предмет", category: .subjects, value: $values.subject)
                    if exchange {
                        CatalogField(service: service, title: "Напарник может помочь с", category: .subjects,
                                     value: $values.offeredSubject)
                    }
                    CatalogField(service: service, title: "Навык", category: .skills, value: $values.skill)
                    choices("Формат занятий", selection: $values.format,
                            options: [("online", "Онлайн"), ("offline", "Очно")])
                    choices("Пол", selection: $values.gender, options: [("female", "Женский"), ("male", "Мужской")])
                    choices("Образование", selection: $values.educationLevel,
                            options: [("school", "Школа"), ("bachelor", "Бакалавриат"), ("master", "Магистратура")])
                    RequestText(title: "Кампус", placeholder: "Название кампуса", text: $values.campus,
                                limit: 150, minimumLines: 1)
                }
                .padding(22)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            Button("Показать анкеты") {
                values.campus = values.campus.trimmed
                apply(values)
                dismiss()
            }
            .buttonStyle(PillStyle(BuddyStyle.pink))
            .disabled(values.campus.trimmed.utf16.count > 150)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .background { Night() }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .tint(BuddyStyle.pink)
    }

    private func choices(_ title: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline)
            Menu {
                Picker(title, selection: selection) {
                    Text("Не важно").tag("")
                    ForEach(options, id: \.0) { option in
                        Text(option.1).tag(option.0)
                    }
                }
            } label: {
                HStack {
                    Text(options.first { $0.0 == selection.wrappedValue }?.1 ?? "Не важно")
                    Spacer()
                    Image(systemName: "chevron.down").font(.subheadline)
                }
                .searchSurface()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
        }
    }
}
