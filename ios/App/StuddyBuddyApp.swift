import APIClient
import DesignSystem
import Domain
import Networking
import SwiftUI

@main
struct StuddyBuddyApp: App {
    @State private var model = LaunchModel.live()

    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(spacing: 24) {
                    AppHeading(title: "Studdy Buddy", subtitle: "Найди напарника для совместной учёбы")
                    switch model.state {
                    case .checking:
                        ProgressView("Проверяем подключение…")
                    case .ready:
                        Label("Сервер доступен", systemImage: "checkmark.circle")
                    case .offline:
                        Text("Не удалось подключиться к серверу.")
                        Button("Повторить") { Task { await model.check() } }
                            .buttonStyle(.borderedProminent)
                    case .unconfigured:
                        Text("Сервер для этой сборки не настроен.")
                    }
                    Text(model.version).font(.footnote).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(32)
            }
            .scrollBounceBehavior(.basedOnSize)
            .task { await model.check() }
        }
    }
}

@MainActor @Observable
final class LaunchModel {
    enum State { case checking, ready, offline, unconfigured }

    private let probe: (any ServerProbe)?
    let version: String
    private(set) var state = State.checking

    init(probe: (any ServerProbe)?, version: String) {
        self.probe = probe
        self.version = version
    }

    static func live(bundle: Bundle = .main) -> LaunchModel {
        func value(_ key: String) -> String { bundle.object(forInfoDictionaryKey: key) as? String ?? "" }
        let config = APIConfiguration(baseURL: value("API_BASE_URL"))
        let version = value("CFBundleShortVersionString") + " (" + value("CFBundleVersion") + ")"
        return LaunchModel(probe: config.map { ReadinessProbe(configuration: $0) }, version: version)
    }

    func check() async {
        guard let probe else {
            state = .unconfigured
            return
        }
        state = .checking
        do {
            try await probe.check()
            if !Task.isCancelled { state = .ready }
        } catch {
            if !Task.isCancelled { state = .offline }
        }
    }
}
