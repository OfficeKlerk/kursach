import DesignSystem
import Domain
import SwiftUI

struct HomeScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                content()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background { Night() }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .tint(BuddyStyle.pink)
    }
}

struct HomeHeading: View {
    let title: String

    var body: some View {
        HStack(spacing: 9) {
            Text(title)
                .font(BuddyStyle.title(20))
                .accessibilityAddTraits(.isHeader)
            Star()
                .fill(BuddyStyle.yellow)
                .frame(width: 17, height: 22)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    func homeCard() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BuddyStyle.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct Badge: View {
    let label: String
    var color = BuddyStyle.pink

    var body: some View {
        Text(label)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.13), in: Capsule())
    }
}

struct RequestSummary: View {
    let request: StudyRequest
    var preview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let exchange = request.modeCode == "exchange"
            Badge(label: exchange ? "Обмен знаниями" : "Учиться вместе",
                  color: exchange ? BuddyStyle.green : BuddyStyle.pink)
            Text(request.subject)
                .font(.title3.bold())
                .lineLimit(preview ? 2 : nil)
            if !request.topic.isEmpty {
                Text(request.topic).font(.headline).lineLimit(preview ? 1 : nil)
            }
            Text(request.taskDescription)
                .foregroundStyle(BuddyStyle.muted)
                .lineLimit(preview ? 3 : nil)
            if exchange && !request.offeredSubject.isEmpty {
                Label(request.offeredSubject, systemImage: "arrow.left.arrow.right")
                    .font(.headline)
                    .foregroundStyle(BuddyStyle.green)
                    .lineLimit(preview ? 1 : nil)
                if !preview && !request.offeredDescription.isEmpty {
                    Text(request.offeredDescription).foregroundStyle(BuddyStyle.muted)
                }
            }
            if !preview && !request.wishes.isEmpty {
                Text("Пожелания").font(.headline)
                Text(request.wishes).foregroundStyle(BuddyStyle.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
