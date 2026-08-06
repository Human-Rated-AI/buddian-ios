import Foundation

// MARK: - Assets

extension APIClient {
    func fetchAssets() async throws -> AssetListResponse {
        try await get("/api/v1/assets")
    }

    struct CreateAssetRequest: Encodable {
        let name: String
        let assetType: String
        let description: String
        let generateImage: Bool
        let enhancePrompt: Bool

        enum CodingKeys: String, CodingKey {
            case name
            case assetType = "asset_type"
            case description
            case generateImage = "generate_image"
            case enhancePrompt = "enhance_prompt"
        }
    }

    func createAsset(name: String, assetType: String, description: String, generateImage: Bool = true, enhancePrompt: Bool = true) async throws -> AssetCreateResponse {
        try await post("/api/v1/assets", body: CreateAssetRequest(
            name: name,
            assetType: assetType,
            description: description,
            generateImage: generateImage,
            enhancePrompt: enhancePrompt
        ))
    }

    struct UpdateAssetRequest: Encodable {
        let name: String?
        let description: String?
        let visibility: String?

        enum CodingKeys: String, CodingKey {
            case name, description, visibility
        }
    }

    func updateAsset(assetId: String, name: String? = nil, description: String? = nil, visibility: String? = nil) async throws -> StatusResponse {
        try await put("/api/v1/assets/\(assetId)", body: UpdateAssetRequest(name: name, description: description, visibility: visibility))
    }

    func deleteAsset(assetId: String) async throws -> StatusResponse {
        try await delete("/api/v1/assets/\(assetId)")
    }
}
