import Foundation

// MARK: - Gmail API Response Models

struct GmailListResponse: Codable, Sendable {
    let messages: [GmailMessageRef]?
    let nextPageToken: String?
    let resultSizeEstimate: Int?
}

struct GmailMessageRef: Codable, Sendable {
    let id: String
    let threadId: String
}

struct GmailMessage: Codable, Sendable {
    let id: String
    let threadId: String
    let snippet: String?
    let payload: GmailPayload?
    let internalDate: String?  // Unix ms timestamp as string
    let labelIds: [String]?

    var receivedDate: Date? {
        guard let dateStr = internalDate, let ms = Double(dateStr) else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }
}

struct GmailPayload: Codable, Sendable {
    let headers: [GmailHeader]?
    let body: GmailBody?
    let parts: [GmailPayload]?
    let mimeType: String?

    func header(_ name: String) -> String? {
        headers?.first { $0.name.lowercased() == name.lowercased() }?.value
    }
}

struct GmailHeader: Codable, Sendable {
    let name: String
    let value: String
}

struct GmailBody: Codable, Sendable {
    let data: String?       // Base64url encoded
    let size: Int?

    var decodedData: Data? {
        guard let base64 = data else { return nil }
        // Convert base64url to standard base64
        let standard = base64
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = standard + String(repeating: "=", count: (4 - standard.count % 4) % 4)
        return Data(base64Encoded: padded)
    }
}

// MARK: - Gmail API Client

final class GmailAPIClient: @unchecked Sendable {

    static let shared = GmailAPIClient()

    private let baseURL = "https://www.googleapis.com/gmail/v1/users/me"
    private let tokenManager = TokenManager.shared
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config)
    }

    // MARK: - List Messages

    /// Fetch list of message IDs matching query.
    /// Uses metadata format (headers only) to minimize quota usage.
    func listMessages(
        query: String,
        pageToken: String? = nil,
        maxResults: Int = 50
    ) async throws -> GmailListResponse {
        var params: [URLQueryItem] = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "maxResults", value: String(maxResults)),
            URLQueryItem(name: "format", value: "metadata")
        ]
        if let token = pageToken {
            params.append(URLQueryItem(name: "pageToken", value: token))
        }
        return try await get(path: "/messages", queryItems: params)
    }

    /// Fetch full message content by ID.
    func getMessage(id: String) async throws -> GmailMessage {
        try await get(path: "/messages/\(id)", queryItems: [
            URLQueryItem(name: "format", value: "full")
        ])
    }

    /// Fetch multiple messages concurrently (max 5 parallel)
    func getMessages(ids: [String]) async throws -> [GmailMessage] {
        try await withThrowingTaskGroup(of: GmailMessage.self) { group in
            let semaphore = AsyncSemaphore(value: 5)
            for id in ids {
                group.addTask {
                    await semaphore.wait()
                    defer { Task { await semaphore.signal() } }
                    return try await self.getMessage(id: id)
                }
            }
            var messages: [GmailMessage] = []
            for try await message in group {
                messages.append(message)
            }
            return messages
        }
    }

    // MARK: - Build Bank Query

    static func bankNotificationQuery(afterDate: Date? = nil) -> String {
        let senders = BankConstants.knownSenderDomains.map { "from:\($0)" }.joined(separator: " OR ")
        var query = "(\(senders))"

        if let afterDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy/MM/dd"
            query += " after:\(formatter.string(from: afterDate))"
        }

        return query
    }

    // MARK: - HTTP Helpers

    private func get<T: Decodable>(path: String, queryItems: [URLQueryItem]) async throws -> T {
        let accessToken = try await tokenManager.validAccessToken()

        var components = URLComponents(string: baseURL + path)!
        components.queryItems = queryItems

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        return try await executeWithRetry(request: request)
    }

    private func executeWithRetry<T: Decodable>(request: URLRequest, maxRetries: Int = 3) async throws -> T {
        var lastError: Error = URLError(.unknown)
        for attempt in 0..<maxRetries {
            do {
                let (data, response) = try await session.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw GmailAPIError.invalidResponse
                }

                switch httpResponse.statusCode {
                case 200...299:
                    return try JSONDecoder().decode(T.self, from: data)
                case 401:
                    throw GmailAPIError.unauthorized
                case 429:
                    // Rate limited: exponential backoff
                    let delay = Double(1 << attempt)
                    try await Task.sleep(for: .seconds(delay))
                    lastError = GmailAPIError.rateLimited
                    continue
                default:
                    throw GmailAPIError.httpError(statusCode: httpResponse.statusCode)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch GmailAPIError.unauthorized {
                throw GmailAPIError.unauthorized
            } catch {
                lastError = error
                if attempt < maxRetries - 1 {
                    let delay = Double(1 << attempt)
                    try await Task.sleep(for: .seconds(delay))
                }
            }
        }
        throw lastError
    }
}

// MARK: - Errors

enum GmailAPIError: LocalizedError {
    case unauthorized
    case rateLimited
    case httpError(statusCode: Int)
    case invalidResponse
    case parseError

    var errorDescription: String? {
        switch self {
        case .unauthorized:          return "Gmail 授權已過期，請重新登入"
        case .rateLimited:           return "Gmail API 請求頻率超限，稍後重試"
        case .httpError(let code):   return "HTTP 錯誤：\(code)"
        case .invalidResponse:       return "無效的回應格式"
        case .parseError:            return "回應解析失敗"
        }
    }
}

// MARK: - Async Semaphore (concurrency limiter)

actor AsyncSemaphore {
    private var value: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(value: Int) { self.value = value }

    func wait() async {
        if value > 0 {
            value -= 1
        } else {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    func signal() {
        if waiters.isEmpty {
            value += 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}
