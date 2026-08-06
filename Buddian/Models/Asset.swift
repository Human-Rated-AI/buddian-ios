import Foundation

struct AssetListResponse: Codable {
    let data: [Asset]
}

struct Asset: Codable, Identifiable {
    let id: String
    let name: String
    let type: String
    let description: String
    let referenceImageUrl: String?
    let createdAt: String?
    let visibility: String

    enum CodingKeys: String, CodingKey {
        case id, name, type, description
        case referenceImageUrl = "reference_image_url"
        case createdAt = "created_at"
        case visibility
    }

    var isPublic: Bool { visibility == "public" }
}

struct AssetCreateResponse: Codable {
    let id: String
    let name: String
    let referenceImageUrl: String?
    let description: String

    enum CodingKeys: String, CodingKey {
        case id, name, description
        case referenceImageUrl = "reference_image_url"
    }
}

struct StatusResponse: Codable {
    let status: String
}
