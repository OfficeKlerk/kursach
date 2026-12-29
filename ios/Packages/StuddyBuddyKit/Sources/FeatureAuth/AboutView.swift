import DesignSystem
import SwiftUI

struct AboutView: View {
    let start: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            avatars
            VStack(spacing: 14) {
                Text("Сложные темы\nпроще вместе")
                    .font(BuddyStyle.title(29))
                    .foregroundStyle(BuddyStyle.pink)
                    .accessibilityAddTraits(.isHeader)
                Text("Найди бадди с общей целью или обменяйся знаниями. Помоги с одной темой, а тебе объяснят другую.")
                    .foregroundStyle(BuddyStyle.muted)
                    .lineSpacing(3)
            }
            .multilineTextAlignment(.center)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { topics }
                VStack(spacing: 6) { topics }
            }
            VStack(alignment: .leading, spacing: 20) {
                step("rectangle.stack", "Листай анкеты", "Выбирай, с кем хочется учиться.", BuddyStyle.green)
                step("heart", "Совпали? Это мэтч", "После взаимной симпатии откроются контакты.", BuddyStyle.pink)
                step("calendar", "Договорись о занятии", "Напиши бадди и выберите удобное время.", BuddyStyle.yellow)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            Button("Начать", action: start)
                .buttonStyle(PillStyle(BuddyStyle.green))
        }
    }

    private var avatars: some View {
        HStack(spacing: -4) {
            initial("М", BuddyStyle.pink)
            Image(systemName: "heart.fill")
                .foregroundStyle(BuddyStyle.pink)
                .frame(width: 32, height: 32)
                .background(.black, in: Circle())
                .zIndex(1)
            initial("А", BuddyStyle.yellow)
        }
        .padding(8)
        .background(BuddyStyle.surface, in: Capsule())
        .accessibilityHidden(true)
    }

    private func initial(_ letter: String, _ color: Color) -> some View {
        Text(letter)
            .foregroundStyle(.black)
            .font(BuddyStyle.title(24))
            .frame(width: 58, height: 58)
            .background(color, in: Circle())
    }

    private var topics: some View {
        ForEach(["Предметы", "Олимпиады", "Экзамены"], id: \.self) { title in
            Text(title)
                .font(.footnote.weight(.semibold))
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(BuddyStyle.surface, in: Capsule())
        }
    }

    private func step(_ icon: String, _ title: String, _ detail: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.black)
                .frame(width: 42, height: 42)
                .background(color, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(BuddyStyle.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
