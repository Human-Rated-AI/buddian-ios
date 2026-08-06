import Foundation

struct VideoModelCatalog: Codable {
    let data: [VideoModel]
    let defaultModelId: String
    let enabledCount: Int

    enum CodingKeys: String, CodingKey {
        case data
        case defaultModelId = "default_model_id"
        case enabledCount = "enabled_count"
    }
}

struct VideoModel: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let provider: String
    let providerName: String
    let description: String
    let status: String
    let enabled: Bool
    let costPerSecondUsd: Double?
    let baseSecondsPerGeneratedSecond: Double
    let durations: [Int]
    let aspectRatios: [String]
    let outputDimensions: [String: OutputDimensions]?
    let inputImages: InputImageCapability?

    enum CodingKeys: String, CodingKey {
        case id, name, provider, description, status, enabled, durations
        case providerName = "provider_name"
        case costPerSecondUsd = "cost_per_second_usd"
        case baseSecondsPerGeneratedSecond = "base_seconds_per_generated_second"
        case aspectRatios = "aspect_ratios"
        case outputDimensions = "output_dimensions"
        case inputImages = "input_images"
    }

    var rateLabel: String {
        let rate = baseSecondsPerGeneratedSecond
        return rate == 1 ? name : "\(name) · \(Int(rate))×"
    }

    var minDuration: Int { durations.min() ?? 4 }
    var maxDuration: Int { 64 }
    var durationStep: Int { durations.reduce(0, gcd) }
}

struct OutputDimensions: Codable, Hashable {
    let width: Int
    let height: Int
}

struct InputImageCapability: Codable, Hashable {
    let maxCount: Int
    let mimeTypes: [String]
    let maxBytesEach: Int?
    let role: String?

    enum CodingKeys: String, CodingKey {
        case maxCount = "max_count"
        case mimeTypes = "mime_types"
        case maxBytesEach = "max_bytes_each"
        case role
    }

    var supportsImages: Bool { maxCount > 0 }
}

struct GenerationSubmitResponse: Codable {
    let jobId: String
    let status: String
    let pramptaStatus: String?
    let modelId: String?
    let estimatedBaseSeconds: Int?
    let estimatedProviderCostUsd: Double?
    let generationBalance: GenerationBalance?
    let totalClips: Int?
    let totalDuration: Int?
    let musicCostUsd: Double?

    enum CodingKeys: String, CodingKey {
        case status
        case jobId = "job_id"
        case pramptaStatus = "prampta_status"
        case modelId = "model_id"
        case estimatedBaseSeconds = "estimated_base_seconds"
        case estimatedProviderCostUsd = "estimated_provider_cost_usd"
        case generationBalance = "generation_balance"
        case totalClips = "total_clips"
        case totalDuration = "total_duration"
        case musicCostUsd = "music_cost_usd"
    }
}

struct GenerationStatus: Codable {
    let jobId: String
    let status: String
    let statusDetail: String?
    let resultUrl: String?
    let pramptaStatus: String?
    let pramptaStatusDetail: String?
    let pramptaConnectRequired: Bool
    let isMultiClip: Bool
    let totalClips: Int
    let clipsGenerated: Int

    enum CodingKeys: String, CodingKey {
        case status
        case jobId = "job_id"
        case statusDetail = "status_detail"
        case resultUrl = "result_url"
        case pramptaStatus = "prampta_status"
        case pramptaStatusDetail = "prampta_status_detail"
        case pramptaConnectRequired = "prampta_connect_required"
        case isMultiClip = "is_multi_clip"
        case totalClips = "total_clips"
        case clipsGenerated = "clips_generated"
    }

    var isSafetyBlocked: Bool {
        status == "failed" && (statusDetail ?? "").lowercased().contains("safety")
    }

    var isPramptaDenied: Bool {
        pramptaStatus == "denied" || (statusDetail ?? "").lowercased().contains("prampta")
            || (pramptaStatusDetail ?? "").lowercased().contains("prampta")
    }
}

struct SuggestSafePromptResponse: Codable {
    let original: String
    let suggested: String
}

private func gcd(_ a: Int, _ b: Int) -> Int {
    b == 0 ? a : gcd(b, a % b)
}
