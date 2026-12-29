import DesignSystem
import Domain
import SwiftUI

struct RequestCard: View {
    let request: StudyRequest
    private var exchange: Bool { request.modeCode == "exchange" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(exchange ? "Обмен знаниями" : "Учиться вместе")
                .font(BuddyStyle.title(16))
                .foregroundStyle(exchange ? BuddyStyle.green : BuddyStyle.pink)
            DetailLine(label: exchange ? "Хочу разобраться в" : "Предмет", value: request.subject)
            if !exchange { DetailLine(label: "Тема", value: request.topic) }
            DetailLine(label: "Моя задача", value: request.taskDescription)
            if exchange {
                Divider()
                DetailLine(label: "Могу помочь с", value: request.offeredSubject)
                DetailLine(label: "Что могу объяснить", value: request.offeredDescription)
            }
            DetailLine(label: "Пожелания", value: request.wishes)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BuddyStyle.surface, in: RoundedRectangle(cornerRadius: 26))
    }
}

private struct DetailLine: View {
    let label: String
    let value: String

    var body: some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(label).font(.subheadline).foregroundStyle(BuddyStyle.muted)
                Text(value).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct CandidateCard: View {
    let service: any BuddyService
    let profile: BuddyProfile

    private var name: String {
        if let age = profile.age { return "\(profile.displayName), \(age)" }
        return profile.displayName
    }

    private var education: String {
        let unit = profile.educationLevel == "school" ? "класс" : "курс"
        let year = profile.course.map { "\($0) \(unit)" } ?? ""
        return [profile.institution, profile.direction, year].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var schedule: String {
        let format = switch profile.format {
        case "online": "Онлайн"
        case "offline": "Очно"
        default: "Онлайн или очно"
        }
        return [format, profile.campus, profile.availability].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                BuddyAvatar(service: service, profile: profile, size: 82)
                VStack(alignment: .leading, spacing: 5) {
                    SearchHeading(name)
                    Text(education).font(.subheadline).foregroundStyle(BuddyStyle.muted)
                }
            }
            if let request = profile.request { RequestCard(request: request) }
            DetailLine(label: "О себе", value: profile.about)
            DetailLine(label: "Три слова о себе", value: profile.traits.joined(separator: " · "))
            DetailLine(label: "Формат занятий", value: schedule)
            DetailLine(label: "Навыки", value: profile.skills.joined(separator: " · "))
            DetailLine(label: "Интересы", value: profile.interests.joined(separator: " · "))
            DetailLine(label: "Достижения", value: profile.achievements.joined(separator: " · "))
        }
    }
}

struct EmptyResults: View {
    let hasMore: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 44))
                .foregroundStyle(BuddyStyle.pink)
                .accessibilityHidden(true)
            SearchHeading(hasMore ? "Есть ещё анкеты" : "Пока нет подходящих анкет")
            if !hasMore {
                Text("Попробуй изменить фильтры или вернись к заявке и выбери другой предмет.")
                    .foregroundStyle(BuddyStyle.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.top, 64)
    }
}

struct MatchCard: View {
    let service: any BuddyService
    let profile: BuddyProfile

    var body: some View {
        VStack(spacing: 20) {
            BuddyAvatar(service: service, profile: profile, size: 120)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.black)
                        .padding(12)
                        .background(BuddyStyle.pink, in: Circle())
                        .accessibilityHidden(true)
                }
            SearchHeading("У вас мэтч!")
            Text(profile.displayName).font(.title2.bold())
            if let link = profile.matchedTelegramURL {
                Text("Теперь вы можете договориться о занятии в Telegram.")
                    .foregroundStyle(BuddyStyle.muted)
                Link(destination: link) { Label("@\(link.lastPathComponent)", systemImage: "paperplane.fill") }
                    .buttonStyle(PillStyle(BuddyStyle.green))
            } else {
                Text("Контакт в Telegram пока не указан. Анкета сохранена в мэтчах.")
                    .foregroundStyle(BuddyStyle.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.top, 20)
    }
}
