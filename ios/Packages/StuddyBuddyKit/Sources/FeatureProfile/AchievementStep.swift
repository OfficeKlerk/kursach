import DesignSystem
import Domain
import SwiftUI
import UniformTypeIdentifiers

struct AchievementStep: View {
    let service: any BuddyService
    @Binding var draft: BuddyProfile
    @Binding var busy: Bool
    @Binding var problem: String?
    @State private var adding = false
    @State private var importing = false

    var body: some View {
        TagEditor(service: service, category: .skills, values: $draft.skills)
        VStack(alignment: .leading, spacing: 14) {
            Text("Достижения · необязательно").font(.headline)
            ForEach(draft.achievements, id: \.self) { name in
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name).bold()
                        if let detail = draft.achievementDetails[name] {
                            Text(detail).foregroundStyle(BuddyStyle.muted).font(.footnote)
                        }
                    }
                    Spacer()
                    Button {
                        draft.achievements.removeAll { $0 == name }
                        draft.achievementDetails[name] = nil
                    } label: { Image(systemName: "minus.circle") }.accessibilityLabel("Убрать \(name)")
                }
            }
            Button { adding = true } label: { Label("Добавить достижение", systemImage: "plus") }
                .font(.subheadline.bold()).disabled(draft.achievements.count >= 30)
        }
        .sheet(isPresented: $adding) { NewAchievement(draft: $draft) }
        certificate
    }

    private var certificate: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Сертификаты и грамоты").font(.headline)
            Button { importing = true } label: {
                Label(draft.certificateID == nil ? "Прикрепить документ" : "Заменить документ",
                      systemImage: draft.certificateID == nil ? "paperclip" : "doc.badge.checkmark")
                    .foregroundStyle(.white)
                    .padding(18).frame(maxWidth: .infinity)
                    .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.plain)
            Text("PDF до 10 МБ. Документ виден только тебе.")
                .font(.footnote).foregroundStyle(BuddyStyle.muted)
            if draft.certificateID != nil { Button("Открепить документ") { draft.certificateID = nil } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url): Task { await upload(url) }
            case .failure(let error): problem = error.localizedDescription
            }
        }
    }

    private func upload(_ url: URL) async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let data = try await Self.document(url)
            draft.certificateID = try await service.uploadPhoto(data, contentType: "application/pdf")
        } catch { problem = error.localizedDescription }
    }

    nonisolated private static func document(_ url: URL) async throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        let limit = 10 * 1024 * 1024
        guard let data = try input.read(upToCount: limit + 1), data.count <= limit else {
            throw BuddyError.server("Выбери непустой PDF до 10 МБ.")
        }
        return data
    }
}

private struct NewAchievement: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var draft: BuddyProfile
    @State private var title = ""
    @State private var year = ""
    @State private var detail = ""

    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { draft.achievements.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
    private var info: String { [year, detail].filter { !$0.isEmpty }.joined(separator: " · ") }
    private var validYear: Bool { year.isEmpty || (year.count == 4 && year.allSatisfy(\.isNumber)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Достижение").font(BuddyStyle.title(21)).foregroundStyle(BuddyStyle.pink)
                Spacer()
                Button("Отмена") { dismiss() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Field("Название", "Например, олимпиада по физике", $title)
                    Field("Год · необязательно", "ГГГГ", $year)
                    Field("Описание · необязательно", "Расскажи о результате", $detail, lines: 3)
                    if duplicate { Text("Это достижение уже есть в списке.") }
                    if !validYear { Text("Укажи год четырьмя цифрами.") }
                }
            }
            Button("Добавить") {
                draft.achievements.append(name)
                draft.achievementDetails[name] = info.isEmpty ? nil : info
                dismiss()
            }
            .buttonStyle(PillStyle(BuddyStyle.pink))
            .disabled(name.isEmpty || duplicate || !validYear || name.utf16.count > 200 || info.utf16.count > 1000)
        }
        .padding(22).background(Night()).tint(BuddyStyle.pink).preferredColorScheme(.dark)
    }
}
