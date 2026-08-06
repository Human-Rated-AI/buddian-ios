import Foundation

// MARK: - Video Generation

extension APIClient {
    func fetchGenerationModels() async throws -> VideoModelCatalog {
        try await get("/api/v1/generate/models")
    }

    struct GenerateRequest: Encodable {
        let prompt: String
        let durationSeconds: Int
        let aspectRatio: String
        let modelId: String
        let inputImages: [InputImage]
        let firstFrameVideoId: Int?
        let enhancePrompt: Bool

        enum CodingKeys: String, CodingKey {
            case prompt
            case durationSeconds = "duration_seconds"
            case aspectRatio = "aspect_ratio"
            case modelId = "model_id"
            case inputImages = "input_images"
            case firstFrameVideoId = "first_frame_video_id"
            case enhancePrompt = "enhance_prompt"
        }
    }

    struct InputImage: Encodable {
        let mimeType: String
        let dataBase64: String
        let filename: String?

        enum CodingKeys: String, CodingKey {
            case mimeType = "mime_type"
            case dataBase64 = "data_base64"
            case filename
        }
    }

    func submitGeneration(_ request: GenerateRequest) async throws -> GenerationSubmitResponse {
        try await post("/api/v1/generate/request", body: request)
    }

    struct MultiClipRequest: Encodable {
        let prompt: String
        let targetDuration: Int
        let modelId: String
        let aspectRatio: String
        let transitions: Bool
        let music: Bool

        enum CodingKeys: String, CodingKey {
            case prompt
            case targetDuration = "target_duration"
            case modelId = "model_id"
            case aspectRatio = "aspect_ratio"
            case transitions
            case music
        }
    }

    func submitMultiClip(_ request: MultiClipRequest) async throws -> GenerationSubmitResponse {
        try await post("/api/v1/generate/multi-clip", body: request)
    }

    func fetchGenerationStatus(jobId: Int) async throws -> GenerationStatus {
        try await get("/api/v1/generate/status/\(jobId)")
    }

    struct SuggestSafePromptRequest: Encodable {
        let prompt: String
        let failedPrompts: [String]

        enum CodingKeys: String, CodingKey {
            case prompt
            case failedPrompts = "failed_prompts"
        }
    }

    func suggestSafePrompt(prompt: String, failedPrompts: [String]) async throws -> SuggestSafePromptResponse {
        try await post("/api/v1/generate/suggest-safe-prompt", body: SuggestSafePromptRequest(prompt: prompt, failedPrompts: failedPrompts))
    }
}
