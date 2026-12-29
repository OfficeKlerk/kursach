import DesignSystem
import Domain
import SwiftUI

public struct OwnProfileView: View {
    private let service: any BuddyService
    private let profile: BuddyProfile
    private let onEdit: () -> Void
    private let onSettings: () -> Void
    private let onSearch: () -> Void

    public init(service: any BuddyService, profile: BuddyProfile, onEdit: @escaping () -> Void,
                onSettings: @escaping () -> Void, onSearch: @escaping () -> Void) {
        self.service = service
        self.profile = profile
        self.onEdit = onEdit
        self.onSettings = onSettings
        self.onSearch = onSearch
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                summary
                requestBlock
                education
                chips("Навыки", profile.skills)
                chips("Хобби и интересы", profile.interests)
                achievements
                contacts
                Button("Редактировать профиль", action: onEdit).buttonStyle(PillStyle())
            }
            .padding(.horizontal, 22).padding(.vertical, 16)
            .frame(maxWidth: 520, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Night()).foregroundStyle(.white).tint(BuddyStyle.pink)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Wordmark(size: 23)
            Spacer()
            Button(action: onEdit) {
                Image(systemName: "square.and.pencil").frame(width: 44, height: 44)
            }.accessibilityLabel("Редактировать профиль")
            Button(action: onSettings) {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }.accessibilityLabel("Настройки")
        }.font(.title2).buttonStyle(.plain)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                BuddyAvatar(service: service, profile: profile, size: 78)
                    .padding(4).overlay(Circle().stroke(BuddyStyle.pink.opacity(0.55)))
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(profile.displayName).font(BuddyStyle.title(20))
                        if let age = profile.age {
                            Text(String(age)).font(.caption.bold()).foregroundStyle(.black)
                                .padding(7).background(BuddyStyle.pink, in: Capsule())
                        }
                    }
                    if !profile.telegram.isEmpty {
                        Text("@\(profile.telegram)").font(.subheadline).foregroundStyle(BuddyStyle.muted)
                    }
                }
            }
            if !profile.traits.isEmpty {
                Text(profile.traits.joined(separator: " · ")).font(.subheadline).foregroundStyle(BuddyStyle.green)
            }
            if !profile.about.isEmpty { Text(profile.about).font(.body).lineSpacing(3) }
        }
        .profileCard()
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(BuddyStyle.pink.opacity(0.65)))
    }

    private var requestBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionName(title: "Текущие заявки")
            if let request = profile.request {
                Button(action: onSearch) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(request.modeCode == "exchange" ? "Обмен знаниями" : "Учиться вместе")
                                .font(.subheadline.bold()).foregroundStyle(BuddyStyle.pink)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                        }
                        Text(request.subject).font(.title3.bold())
                        Text(request.taskDescription).foregroundStyle(BuddyStyle.muted)
                        if !request.offeredSubject.isEmpty { Text("Могу помочь с \(request.offeredSubject)") }
                    }
                    .multilineTextAlignment(.leading).profileCard()
                }.buttonStyle(.plain).accessibilityHint("Посмотреть или изменить заявку")
            } else {
                Button("Создать заявку", action: onSearch).buttonStyle(PillStyle(BuddyStyle.pink))
            }
        }
    }

    private var education: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionName(title: "Образование")
            LazyVGrid(columns: [.init(.flexible(), alignment: .topLeading),
                                .init(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: 18) {
                info("Уровень", level, icon: "graduationcap")
                info("Место учёбы", profile.institution, icon: "building.columns")
                if let year = profile.course {
                    info(profile.educationLevel == "school" ? "Класс" : "Курс", String(year), icon: "calendar")
                }
                info("Направление", profile.direction, icon: "book.closed")
                info("Должность", profile.jobTitle, icon: "briefcase")
                info("Место работы", profile.employer, icon: "building.2")
                info("Кампус", profile.campus, icon: "mappin")
                info("Удобное время", profile.availability, icon: "clock")
            }.profileCard()
        }
    }

    private var level: String {
        switch profile.educationLevel {
        case "school": "Школа"
        case "bachelor": "Бакалавриат"
        case "master": "Магистратура"
        default: ""
        }
    }

    @ViewBuilder private func info(_ title: String, _ detail: String, icon: String) -> some View {
        if !detail.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon).foregroundStyle(BuddyStyle.pink).font(.caption.bold())
                Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func chips(_ title: String, _ list: [String]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionName(title: title)
                ChipFlow { ForEach(list, id: \.self) { Chip(label: $0) } }
            }
        }
    }

    @ViewBuilder private var achievements: some View {
        if !profile.achievements.isEmpty || profile.certificateID != nil {
            VStack(alignment: .leading, spacing: 14) {
                SectionName(title: "Достижения")
                ForEach(profile.achievements, id: \.self) { name in
                    VStack(alignment: .leading, spacing: 5) {
                        Label(name, systemImage: "medal").font(.headline)
                        if let detail = profile.achievementDetails[name] {
                            Text(detail).foregroundStyle(BuddyStyle.muted)
                        }
                    }.profileCard()
                }
                if profile.certificateID != nil {
                    Label("Сертификат PDF · виден только тебе", systemImage: "lock.fill")
                        .font(.footnote).foregroundStyle(BuddyStyle.muted)
                }
            }
        }
    }

    private var contacts: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionName(title: "Ссылки и контакты")
            info("Электронная почта · только для тебя", profile.email, icon: "envelope")
            if !profile.telegram.isEmpty {
                info("Telegram · после мэтча", "@\(profile.telegram)", icon: "paperplane")
            }
        }
    }
}

private extension View {
    func profileCard() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(BuddyStyle.surface.opacity(0.82), in: RoundedRectangle(cornerRadius: 24))
    }
}
