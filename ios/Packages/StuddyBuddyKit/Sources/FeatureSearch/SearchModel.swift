import Domain
import Foundation
import Observation

@MainActor @Observable
final class SearchModel {
    enum Screen: Equatable {
        case modes, form, preview, results, match
    }

    enum Action: Equatable {
        case search, apply(SearchFilters), choose(BuddyChoice), nextPage
    }

    let service: any BuddyService
    private let onSaved: (StudyRequest) -> Void
    private let onMatched: () -> Void
    private var saved: StudyRequest?
    private var page = CandidatePage()
    private(set) var match: BuddyProfile?
    private(set) var filters = SearchFilters()
    private(set) var interestSent = false
    var screen: Screen
    var request: StudyRequest
    var action: Action?
    var problem: String?

    init(service: any BuddyService, profile: BuddyProfile, onSaved: @escaping (StudyRequest) -> Void,
         onMatched: @escaping () -> Void) {
        self.service = service
        self.onSaved = onSaved
        self.onMatched = onMatched
        saved = profile.request
        request = profile.request ?? StudyRequest()
        screen = profile.request == nil ? .modes : .preview
    }

    var candidate: BuddyProfile? { page.items.first }
    var hasMore: Bool { page.nextCursor != nil }
    var isExchange: Bool { request.modeCode == "exchange" }

    func select(exchange: Bool) {
        request.modeCode = exchange ? "exchange" : "together"
        screen = .form
    }

    func back(dismiss: () -> Void) {
        switch screen {
        case .modes:
            if let saved {
                request = saved
                screen = .preview
            } else {
                dismiss()
            }
        case .form: screen = .modes
        case .preview:
            if saved == request { dismiss() } else { screen = .form }
        case .results: screen = .preview
        case .match: continueSearch()
        }
    }

    func preview() {
        var draft = request
        draft.subject = draft.subject.trimmed
        draft.taskDescription = draft.taskDescription.trimmed
        draft.topic = isExchange ? "" : draft.topic.trimmed
        draft.offeredSubject = isExchange ? draft.offeredSubject.trimmed : ""
        draft.offeredDescription = isExchange ? draft.offeredDescription.trimmed : ""
        draft.wishes = draft.wishes.trimmed
        guard !draft.subject.isEmpty, !draft.taskDescription.isEmpty else {
            problem = "Укажи предмет и опиши задачу."
            return
        }
        guard !isExchange || !draft.offeredSubject.isEmpty else {
            problem = "Укажи, с каким предметом можешь помочь."
            return
        }
        guard draft.subject.utf16.count <= 120, draft.offeredSubject.utf16.count <= 120,
              draft.taskDescription.utf16.count <= 2000, draft.offeredDescription.utf16.count <= 2000,
              draft.topic.utf16.count <= 200, draft.wishes.utf16.count <= 1000 else {
            problem = "Сократи текст в полях, отмеченных розовым."
            return
        }
        request = draft
        screen = .preview
    }

    func continueSearch() {
        interestSent = false
        match = nil
        screen = .results
        if candidate == nil && hasMore { action = .nextPage }
    }

    func run() async {
        guard let action else { return }
        defer { self.action = nil }
        do {
            switch action {
            case .search:
                interestSent = false
                if request != saved {
                    let result = try await service.saveRequest(request)
                    try Task.checkCancellation()
                    saved = result
                    request = result
                    filters = SearchFilters()
                    onSaved(result)
                }
                try await load(filters)
            case let .apply(updated):
                try await load(updated)
                interestSent = false
            case .nextPage:
                try await load(filters, cursor: page.nextCursor)
            case let .choose(kind):
                try await choose(kind)
            }
        } catch is CancellationError {
            return
        } catch {
            problem = (error as? BuddyError)?.localizedDescription ?? "Не удалось выполнить запрос. Попробуй ещё раз."
        }
    }

    private func load(_ selected: SearchFilters, cursor: String? = nil) async throws {
        let result = try await service.candidates(filters: selected, cursor: cursor)
        try Task.checkCancellation()
        filters = selected
        page = result
        screen = .results
    }

    private func choose(_ kind: BuddyChoice) async throws {
        guard var user = candidate else { return }
        let result = try await service.choose(id: user.id, kind: kind)
        try Task.checkCancellation()
        page.items.removeFirst()
        interestSent = kind == .interested && !result.matched
        if result.matched {
            user.telegram = result.telegram
            user.matchID = result.matchID
            user.chatID = result.chatID
            match = user
            screen = .match
            onMatched()
        } else if candidate == nil, let cursor = page.nextCursor {
            try await load(filters, cursor: cursor)
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
