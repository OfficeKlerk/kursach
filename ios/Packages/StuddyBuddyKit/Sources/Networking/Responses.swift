import APIClient
import Domain
import Foundation

extension APIResponse {
    private struct Problem: Decodable {
        let code: String?
        let errors: [String: [String]]?
    }

    func checked() throws -> Data {
        guard !(200...299).contains(status) else { return data }
        let problem = try? JSONDecoder().decode(Problem.self, from: data)
        if let fields = problem?.errors, !fields.isEmpty {
            throw BuddyError.validation(fields)
        }
        throw BuddyError.server(message(for: problem?.code))
    }

    private func message(for code: String?) -> String {
        switch code {
        case "invalid_credentials": "Неверная почта или пароль."
        case "invalid_code": "Код неверный или уже истёк. Проверьте код или запросите новый."
        case "invalid_reset_token": "Подтверждение устарело. Запросите новый код."
        case "email_taken": "Эта почта уже зарегистрирована. Войдите или восстановите пароль."
        case "mail_unavailable": "Не удалось отправить письмо. Попробуйте позже."
        case "profile_required": "Сначала заполните профиль."
        case "request_required": "Сначала создайте заявку на поиск бадди."
        default: statusMessage
        }
    }

    private var statusMessage: String {
        switch status {
        case 400: "Проверьте введённые данные."
        case 403: "Нет доступа к этому действию."
        case 404: "Данные не найдены или больше недоступны."
        case 409: "Данные изменились. Обновите страницу и повторите попытку."
        case 413: "Выберите файл меньшего размера."
        case 415: "Выберите файл JPEG, PNG, HEIC или PDF."
        case 429: "Слишком много попыток. Попробуйте через минуту."
        default: "Сервер временно недоступен. Попробуйте позже."
        }
    }

    func decoded<Value: Decodable>(_ type: Value.Type) throws -> Value {
        let bytes = try checked()
        do {
            return try JSONDecoder().decode(type, from: bytes)
        } catch {
            throw BuddyError.badResponse
        }
    }
}

extension APITransport {
    func execute(_ request: APIRequest, token: String? = nil) async throws -> APIResponse {
        do {
            try Task.checkCancellation()
            return try await send(request, accessToken: token)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is URLError {
            throw BuddyError.offline
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw BuddyError.badResponse
        }
    }
}
