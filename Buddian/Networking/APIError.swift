import Foundation

enum APIError: Error, LocalizedError {
    case invalidURL
    case noData
    case decodingFailed(Error)
    case serverError(Int, String?)
    case networkError(Error)

    var statusCode: Int? {
        if case .serverError(let code, _) = self {
            return code
        }
        return nil
    }

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .noData:
            return "No data received"
        case .decodingFailed(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .serverError(let code, let message):
            if let message, !message.isEmpty, !message.hasPrefix("<") {
                return message
            }
            return "Server error \(code)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}
