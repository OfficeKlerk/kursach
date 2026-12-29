import DesignSystem
import Domain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

struct PersonalStep: View {
    let service: any BuddyService
    @Binding var draft: BuddyProfile
    @Binding var busy: Bool
    @Binding var problem: String?
    @State private var photo: PhotosPickerItem?
    @State private var choosingPhoto = false
    @State private var choosingDate = false

    var body: some View {
        Text("Расскажи немного о себе, чтобы найти партнёра для учёбы")
            .font(.subheadline).foregroundStyle(BuddyStyle.muted)
        Button { choosingPhoto = true } label: { photoLabel }
            .buttonStyle(.plain)
            .photosPicker(isPresented: $choosingPhoto, selection: $photo, matching: .images,
                          preferredItemEncoding: .compatible)
            .onChange(of: photo) { _, item in
                if let item { Task { await upload(item) } }
            }
        if draft.photoID != nil {
            Button("Убрать фото") { draft.photoID = nil }.font(.subheadline)
        }
        Field("Имя", "Как к тебе обращаться?", $draft.displayName)
        Options(title: "Пол · необязательно",
                choices: [("female", "Женский"), ("male", "Мужской"), ("", "Не указывать")],
                selection: $draft.gender)
        birthday
    }

    private var photoLabel: some View {
        VStack(spacing: 12) {
            if draft.photoID != nil {
                BuddyAvatar(service: service, profile: draft, size: 92)
            } else {
                Image(systemName: "camera.fill").font(.title2).foregroundStyle(BuddyStyle.pink)
                    .frame(width: 72, height: 72).background(.black, in: Circle())
                    .overlay(alignment: .topTrailing) {
                        Star().fill(BuddyStyle.green).frame(width: 19, height: 19)
                    }
            }
            Text(draft.photoID == nil ? "Добавить фото" : "Изменить фото").font(.headline)
            if draft.photoID == nil { Text("Необязательно").font(.footnote).foregroundStyle(BuddyStyle.muted) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 22)
        .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private var birthday: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Дата рождения").font(.subheadline.bold())
            Button { choosingDate = true } label: {
                HStack {
                    Text(BirthdayRules.label(draft.birthDate))
                        .foregroundStyle(draft.birthDate.isEmpty ? BuddyStyle.muted : .white)
                    Spacer()
                    Image(systemName: "calendar").foregroundStyle(BuddyStyle.pink)
                }
                .padding(15).background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain)
            Text("Другие увидят только возраст.").font(.footnote).foregroundStyle(BuddyStyle.muted)
        }
        .sheet(isPresented: $choosingDate) {
            BirthDate(value: draft.birthDate) { draft.birthDate = $0; draft.age = nil }
                .presentationDetents([.medium]).preferredColorScheme(.dark)
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        busy = true
        problem = nil
        defer { busy = false; photo = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw BuddyError.server("Не удалось прочитать фотографию.")
            }
            #if canImport(UIKit)
            guard let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85) else {
                throw BuddyError.server("Выбери другую фотографию.")
            }
            let file = (jpeg, "image/jpeg")
            #else
            let type = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
            let file = (data, type)
            #endif
            guard file.0.count <= 10 * 1024 * 1024 else { throw BuddyError.server("Фото больше 10 МБ.") }
            draft.photoID = try await service.uploadPhoto(file.0, contentType: file.1)
        } catch { problem = error.localizedDescription }
    }
}

enum BirthdayRules {
    static var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }

    static func label(_ value: String) -> String {
        guard let date = formatter.date(from: value) else { return "ДД.ММ.ГГГГ" }
        return date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "ru_RU")))
    }

    static func range(today: Date = .now) -> ClosedRange<Date> {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.date(from: utc.dateComponents([.year, .month, .day], from: today)) ?? today
        let lower = calendar.date(byAdding: .year, value: -121, to: day) ?? .distantPast
        let upper = calendar.date(byAdding: .year, value: -1, to: day) ?? day
        return (calendar.date(byAdding: .day, value: 1, to: lower) ?? lower)...upper
    }

    static func accepts(_ value: String, today: Date = .now) -> Bool {
        guard !value.isEmpty else { return true }
        let parser = formatter
        guard let date = parser.date(from: value), parser.string(from: date) == value else { return false }
        return range(today: today).contains(date)
    }
}

private struct BirthDate: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    let value: String
    let save: (String) -> Void

    init(value: String, save: @escaping (String) -> Void) {
        self.value = value
        self.save = save
        let fallback = Calendar.current.date(byAdding: .year, value: -18, to: .now) ?? .now
        _date = State(initialValue: BirthdayRules.formatter.date(from: value) ?? fallback)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button("Отмена") { dismiss() }
                Spacer()
                Button("Готово") { save(BirthdayRules.formatter.string(from: date)); dismiss() }.bold()
            }
            DatePicker("Дата рождения", selection: $date, in: BirthdayRules.range(), displayedComponents: .date)
                #if os(iOS)
                .datePickerStyle(.wheel)
                #endif
                .environment(\.locale, Locale(identifier: "ru_RU"))
            if !value.isEmpty { Button("Убрать дату") { save(""); dismiss() } }
        }.padding(24).tint(BuddyStyle.pink)
    }
}
