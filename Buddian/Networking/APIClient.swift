import Foundation

@MainActor
class APIClient {
    static let shared = APIClient()

    private let baseURL: URL
    private let session: URLSession

    var sessionToken: String?

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        self.session = URLSession(configuration: config)
        self.baseURL = Self.configuredBaseURL()

        // Restore session from Keychain on init
        sessionToken = SessionManager.shared.sessionToken
    }

    private static func configuredBaseURL() -> URL {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-UITestBaseURL"), index + 1 < args.count,
           let url = URL(string: args[index + 1]) {
            return url
        }
        return URL(string: "https://api.buddian.com")!
    }

    // MARK: - Core request

    private func makeRequest(
        method: String,
        path: String,
        query: [URLQueryItem]? = nil,
        body: (any Encodable)? = nil
    ) throws -> URLRequest {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if let query, !query.isEmpty {
            components?.queryItems = query
        }
        guard let url = components?.url else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        if let token = sessionToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func request<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem]? = nil,
        body: (any Encodable)? = nil
    ) async throws -> T {
        let request = try makeRequest(method: method, path: path, query: query, body: body)

        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingFailed(error)
        }
    }

    private func requestNoContent(
        method: String,
        path: String,
        query: [URLQueryItem]? = nil,
        body: (any Encodable)? = nil
    ) async throws {
        let request = try makeRequest(method: method, path: path, query: query, body: body)
        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)
    }

    func rawData(
        method: String = "GET",
        path: String,
        query: [URLQueryItem]? = nil
    ) async throws -> Data {
        let request = try makeRequest(method: method, path: path, query: query)
        let (data, response) = try await session.data(for: request)
        try validateResponse(response, data: data)
        return data
    }

    private func validateResponse(_ response: URLResponse, data: Data) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.networkError(URLError(.badServerResponse))
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let detail = Self.errorDetail(from: data)
            throw APIError.serverError(httpResponse.statusCode, detail)
        }
    }

    private static func errorDetail(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let detail = json["detail"] as? String, !detail.isEmpty {
            return detail
        }
        if let detail = json["detail"] as? [String: Any],
           let message = detail["message"] as? String {
            return message
        }
        return nil
    }

    // MARK: - Convenience

    func get<T: Decodable>(_ path: String, query: [URLQueryItem]? = nil) async throws -> T {
        try await request(method: "GET", path: path, query: query)
    }

    func post<T: Decodable>(_ path: String, body: (any Encodable)? = nil) async throws -> T {
        try await request(method: "POST", path: path, body: body)
    }

    func postNoContent(_ path: String, body: (any Encodable)? = nil) async throws {
        try await requestNoContent(method: "POST", path: path, body: body)
    }

    func put<T: Decodable>(_ path: String, body: (any Encodable)? = nil) async throws -> T {
        try await request(method: "PUT", path: path, body: body)
    }

    func putNoContent(_ path: String, body: (any Encodable)? = nil) async throws {
        try await requestNoContent(method: "PUT", path: path, body: body)
    }

    func delete<T: Decodable>(_ path: String) async throws -> T {
        try await request(method: "DELETE", path: path)
    }
}
