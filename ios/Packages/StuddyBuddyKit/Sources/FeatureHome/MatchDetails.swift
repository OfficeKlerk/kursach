import DesignSystem
import Domain
import SwiftUI

struct MatchDetails: View {
    let service: any BuddyService
    let profile: BuddyProfile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BuddyBack { dismiss() }
                Spacer()
                Badge(label: "Это мэтч", color: BuddyStyle.green)
            }
            .padding(.leading, 8)
            .padding(.trailing, 22)
            .padding(.top, 8)
            .frame(maxWidth: 480)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    identity
                    if let request = profile.request {
                        RequestSummary(request: request).homeCard()
                    }
                    if !profile.about.isEmpty {
                        HomeHeading(title: "О себе")
                        Text(profile.about).lineSpacing(3)
                    }
                    studyInfo
                    tags("Навыки", profile.skills, color: BuddyStyle.green)
                    tags("Интересы", profile.interests, color: BuddyStyle.pink)
                    tags("Качества", profile.traits, color: BuddyStyle.yellow)
                    achievements
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .frame(maxWidth: 480, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            contact
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .frame(maxWidth: 480)
        }
        .background { Night() }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .tint(BuddyStyle.pink)
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 540)
        #endif
    }

    private var identity: some View {
        VStack(spacing: 12) {
            BuddyAvatar(service: service, profile: profile, size: 96)
            Text(profile.nameWithAge)
                .font(BuddyStyle.title(23))
                .foregroundStyle(BuddyStyle.pink)
                .accessibilityAddTraits(.isHeader)
            if !profile.institution.isEmpty {
                Text(profile.institution).font(.headline)
            }
            let education = [profile.direction, profile.course.map { "\($0) курс" } ?? ""]
            let employment = [profile.jobTitle, profile.employer]
            summary(education)
            summary(employment)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func summary(_ parts: [String]) -> some View {
        let value = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        if !value.isEmpty {
            Text(value).font(.subheadline).foregroundStyle(BuddyStyle.muted)
        }
    }

    @ViewBuilder private var studyInfo: some View {
        if profile.studyFormat != nil || !profile.campus.isEmpty || !profile.availability.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                if let format = profile.studyFormat {
                    Label(format, systemImage: "person.2")
                }
                if !profile.campus.isEmpty {
                    Label(profile.campus, systemImage: "mappin.and.ellipse")
                }
                if !profile.availability.isEmpty {
                    Label(profile.availability, systemImage: "clock")
                }
            }
            .font(.subheadline)
            .homeCard()
        }
    }

    @ViewBuilder private func tags(_ title: String, _ values: [String], color: Color) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading) {
                    ForEach(values.indices, id: \.self) { index in
                        Badge(label: values[index], color: color)
                    }
                }
            }
        }
    }

    @ViewBuilder private var achievements: some View {
        if !profile.achievements.isEmpty {
            HomeHeading(title: "Достижения")
            ForEach(profile.achievements.indices, id: \.self) { index in
                let title = profile.achievements[index]
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.headline)
                    if let detail = profile.achievementDetails[title], !detail.isEmpty {
                        Text(detail).foregroundStyle(BuddyStyle.muted)
                    }
                }
                .homeCard()
            }
        }
    }

    @ViewBuilder private var contact: some View {
        if let link = profile.matchedTelegramURL {
            Link(destination: link) {
                Label("Написать в Telegram", systemImage: "paperplane.fill")
                    .font(BuddyStyle.title(15))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(BuddyStyle.green, in: Capsule())
            }
            .buttonStyle(.plain)
        } else {
            Text("Контакт в Telegram пока недоступен.")
                .font(.subheadline)
                .foregroundStyle(BuddyStyle.muted)
        }
    }
}
