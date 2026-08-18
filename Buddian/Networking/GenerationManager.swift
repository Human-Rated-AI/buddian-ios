import SwiftUI

/// App-wide state for an in-flight video generation.
///
/// Lives outside `CreateView` so progress survives tab switches and the
/// Create tab re-shows the overlay when the user comes back. Also enforces
/// one generation at a time client-side (the server rejects concurrent
/// requests with 409).
@MainActor
final class GenerationManager: ObservableObject {
    static let shared = GenerationManager()

    @Published var isSubmitting = false
    @Published var isActive = false
    @Published var jobID: Int?
    @Published var isMultiClip = false
    @Published var progressText = ""
    @Published var errorMessage: String?
    @Published var safetyBlocked = false
    @Published var pramptaDenied = false
    @Published var pramptaDetail = ""
    @Published var pramptaConnectRequired = false
    @Published var failedPrompts: [String] = []

    private var pollTask: Task<Void, Never>?
    private var lastPrompt = ""

    private init() {}

    func beginSubmit() {
        isSubmitting = true
        progressText = "Submitting..."
    }

    func endSubmit() {
        isSubmitting = false
    }

    func start(jobID: Int, multiClip: Bool, prompt: String) {
        self.jobID = jobID
        isMultiClip = multiClip
        lastPrompt = prompt
        isSubmitting = false
        isActive = true
        progressText = "Job queued (ID: \(jobID)). Polling..."
        pollTask = Task { await poll(jobID: jobID, multiClip: multiClip) }
    }

    func dismiss() {
        pollTask?.cancel()
        pollTask = nil
        isActive = false
        isSubmitting = false
        jobID = nil
        safetyBlocked = false
        pramptaDenied = false
        pramptaConnectRequired = false
        errorMessage = nil
        progressText = ""
    }

    private func poll(jobID: Int, multiClip: Bool) async {
        let maxAttempts = multiClip ? 1440 : 120
        for attempt in 0..<maxAttempts {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if Task.isCancelled { return }
            do {
                let status = try await APIClient.shared.fetchGenerationStatus(jobId: jobID)
                if status.status == "completed" {
                    isActive = false
                    progressText = "Done!"
                    await UserStore.shared.refresh()
                    if let url = status.resultUrl {
                        openResult(url: url, jobID: jobID)
                    }
                    return
                }
                if status.status == "failed" {
                    isActive = false
                    if status.isSafetyBlocked {
                        safetyBlocked = true
                        progressText = "This prompt was blocked by the video provider's safety policy."
                        failedPrompts.append(lastPrompt)
                    } else if status.isPramptaDenied {
                        pramptaDenied = true
                        pramptaDetail = status.statusDetail ?? status.pramptaStatusDetail ?? "Generation declined by PRAMPTA policy."
                        progressText = ""
                    } else if status.pramptaConnectRequired {
                        pramptaConnectRequired = true
                        progressText = "Prampta connection required."
                    } else {
                        errorMessage = status.statusDetail ?? "Generation failed"
                        progressText = "Failed: \(status.statusDetail ?? "Unknown error")"
                    }
                    return
                }
                progressText = progressText(for: status, attempt: attempt)
            } catch {
                errorMessage = error.localizedDescription
                NSLog("[GenerationManager] Poll failed: \(error)")
                if attempt > maxAttempts - 2 {
                    isActive = false
                    progressText = "Generation timed out"
                    return
                }
            }
        }
        isActive = false
        progressText = "Generation timed out"
    }

    private func progressText(for status: GenerationStatus, attempt: Int) -> String {
        if ["pending", "running"].contains(status.pramptaStatus ?? "") {
            return "Checking Prampta authorization..."
        }
        if status.isMultiClip && status.totalClips > 0 {
            if status.clipsGenerated >= status.totalClips {
                return "Assembling final video (concatenating \(status.totalClips) clips)..."
            }
            let percent = Int(Double(status.clipsGenerated) / Double(status.totalClips) * 100)
            return "Generating clip \(status.clipsGenerated + 1)/\(status.totalClips) — \(percent)%"
        }
        return "Rendering... \((attempt + 1) * 5)s elapsed"
    }

    private func openResult(url: String, jobID: Int) {
        // Present the watch screen for the finished video.
        let watch = VideoPlayerView(videoId: jobID, initialTitle: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            let hosting = UIHostingController(rootView: watch)
            root.present(hosting, animated: true)
        }
    }
}
