import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct CreateView: View {
    @ObservedObject var userStore = UserStore.shared
    @StateObject private var iapManager = IAPManager.shared

    // Catalog
    @State private var catalog: VideoModelCatalog?
    @State private var models: [VideoModel] = []

    // Form state
    @State private var mode: CreateMode = .standard
    @State private var prompt = ""
    @State private var topic = ""
    @State private var enhancePrompt = true
    @State private var duration = 8
    @State private var longFormDuration = 120
    @State private var orientation = "16:9"
    @State private var modelID: String?
    @State private var transitions = true
    @State private var music = true

    // First frame
    @State private var firstFrameImage: UIImage?
    @State private var firstFrameVideoID: Int?
    @State private var myVideos: [MyVideo] = []
    @State private var isPickingLastFrame = false

    // Submission
    @State private var isSubmitting = false
    @State private var isPolling = false
    @State private var progressText = ""
    @State private var jobID: Int?
    @State private var errorMessage: String?
    @State private var safetyBlocked = false
    @State private var pramptaDenied = false
    @State private var pramptaDetail = ""
    @State private var pramptaConnectRequired = false
    @State private var failedPrompts: [String] = []
    @State private var showPurchases = false

    enum CreateMode: String, CaseIterable {
        case standard = "Standard"
        case longForm = "Long-form"
    }

    var body: some View {
        NavigationStack {
            Group {
                if userStore.user == nil && userStore.isLoading {
                    ProgressView("Loading...")
                } else if !userStore.studioAccess {
                    PurchaseGateView { showPurchases = true }
                } else {
                    createForm
                }
            }
            .navigationTitle("Create")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Text("Base Seconds")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(userStore.generationSeconds)s")
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .sheet(isPresented: $showPurchases) {
                ProfileView(initialTab: .purchases)
            }
            .sheet(isPresented: $isPickingLastFrame) {
                lastFramePicker
            }
            .overlay {
                if isPolling || isSubmitting {
                    progressOverlay
                }
            }
            .task {
                await load()
            }
        }
    }

    // MARK: - Form

    private var createForm: some View {
        Form {
            Section("What do you want to create?") {
                Picker("Mode", selection: $mode) {
                    ForEach(CreateMode.allCases, id: \.self) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            if mode == .standard {
                standardSection
            } else {
                longFormSection
            }
        }
    }

    private var standardSection: some View {
        Group {
            Section("Prompt") {
                TextEditor(text: $prompt)
                    .frame(minHeight: 100)
                    .onChange(of: prompt) { _ in resetGeneration() }
                Text("Describe your video, e.g. 'a cinematic shot of a dragon flying over a mountain at sunset'")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Enhance prompt with AI (recommended)", isOn: $enhancePrompt)
                    .tint(Color.accentColor)
            }

            Section("Duration") {
                HStack {
                    Text("\(duration)s total.")
                        .fontWeight(.medium)
                    Spacer()
                    Text("Approx. \(duration / (models.first(where: { $0.id == modelID })?.durations.min() ?? 4) > 0 ? duration / (models.first(where: { $0.id == modelID })?.durations.min() ?? 4) : 1) clip\(duration / (models.first(where: { $0.id == modelID })?.durations.min() ?? 4) > 1 ? "s" : "")(\((models.first(where: { $0.id == modelID })?.durations.min() ?? 4))s/clip)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField("Duration", value: $duration, format: .number)
                    .keyboardType(.numberPad)
                Slider(
                    value: Binding(
                        get: { Double(duration) },
                        set: { duration = Int($0) }
                    ),
                    in: Double(selectedModel?.minDuration ?? 4)...Double(selectedModel?.maxDuration ?? 64),
                    step: Double(selectedModel?.durationStep ?? 4)
                )
                .tint(Color.accentColor)
            }

            Section("Orientation") {
                Picker("Orientation", selection: $orientation) {
                    Text("Landscape (16:9)").tag("16:9")
                    Text("Portrait (9:16)").tag("9:16")
                }
                .pickerStyle(.segmented)
            }

            Section("Model") {
                if catalog == nil && models.isEmpty {
                    HStack {
                        ProgressView()
                        Text("Loading models...")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Model", selection: Binding(
                        get: { modelID ?? "" },
                        set: { modelID = $0 }
                    )) {
                        ForEach(models) { model in
                            Text(model.rateLabel).tag(model.id)
                        }
                    }
                    .onChange(of: modelID) { _ in syncModelDefaults() }

                    if let model = selectedModel {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Base-second rate: \(Int(model.baseSecondsPerGeneratedSecond))×; this \(duration)s video uses \(costSeconds) base seconds. Provider cost: \(String(format: "$%.2f", providerCost)). Provider: \(model.providerName).")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if let model = selectedModel, model.inputImages?.supportsImages == true {
                firstFrameSection
            }

            Section("Estimated Cost") {
                HStack {
                    Text("Consumption")
                    Spacer()
                    Text("\(costSeconds) base seconds")
                        .fontWeight(.medium)
                }
                if let balance = userStore.user?.generationBalance {
                    HStack {
                        Text("Balance")
                        Spacer()
                        Text("\(balance.total) base seconds")
                            .foregroundStyle(.secondary)
                    }
                }
                if let free = userStore.user?.dailyFreeVideo, free.eligible {
                    HStack {
                        Text("Free daily video")
                        Spacer()
                        Text("\(free.remainingSeconds)s remaining today")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                PrimaryButton(title: generateButtonTitle, action: submit, isDisabled: !canGenerate || isSubmitting || isPolling)
            }
        }
    }

    private var longFormSection: some View {
        Group {
            Section("Topic") {
                TextEditor(text: $topic)
                    .frame(minHeight: 100)
                    .onChange(of: topic) { _ in resetGeneration() }
                Text("Describe your long-form video, e.g. 'A peaceful walk through a Japanese garden, from morning mist to sunset.'")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Total length") {
                HStack {
                    TextField("Total length (30s – 1h)", value: $longFormDuration, format: .number)
                        .keyboardType(.numberPad)
                    Text("seconds")
                        .foregroundStyle(.secondary)
                }
                Slider(value: Binding(
                    get: { Double(longFormDuration) },
                    set: { longFormDuration = Int($0) }
                ), in: 30...3600, step: 15)
                .tint(Color.accentColor)
            }

            Section("Orientation") {
                Picker("Orientation", selection: $orientation) {
                    Text("Landscape (16:9)").tag("16:9")
                    Text("Portrait (9:16)").tag("9:16")
                }
                .pickerStyle(.segmented)
            }

            Section("Model") {
                if models.isEmpty {
                    HStack {
                        ProgressView()
                        Text("Loading models...")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Model", selection: Binding(
                        get: { modelID ?? "" },
                        set: { modelID = $0 }
                    )) {
                        ForEach(models) { model in
                            Text(model.rateLabel).tag(model.id)
                        }
                    }
                }
            }

            Section {
                Toggle("Dissolve transitions at cuts", isOn: $transitions)
                    .tint(Color.accentColor)
                Toggle("Cinematic score (Lyria)", isOn: $music)
                    .tint(Color.accentColor)
            }

            Section("Estimate") {
                Text("≈ \(longFormClips) clips of up to \(selectedModel?.durations.max() ?? 8)s each · \(longFormCostSeconds) base seconds · est. \(longFormMinutes) of video · typically \(longFormMinutes) minutes to generate\(music ? " · +Lyria score ($0.08 per ≤3 min)" : "")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section {
                PrimaryButton(title: "Generate Long-Form Video", action: submit, isDisabled: !canGenerate || isSubmitting || isPolling)
            }
        }
    }

    private var firstFrameSection: some View {
        Section("First frame") {
            PhotosPicker(selection: Binding(
                get: { nil },
                set: { item in
                    guard let item else { return }
                    Task { await loadFirstFrame(from: item) }
                }
            ), matching: .images) {
                Label(firstFrameImage == nil ? "Upload first frame" : "Replace first frame", systemImage: "photo.on.rectangle")
            }

            if !myVideos.isEmpty {
                Button("Use last frame from a video…") {
                    isPickingLastFrame = true
                }
            }

            if let image = firstFrameImage {
                HStack {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Spacer()
                    Button("Remove") {
                        firstFrameImage = nil
                        firstFrameVideoID = nil
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }
        }
    }

    private var lastFramePicker: some View {
        NavigationStack {
            List(myVideos.filter { $0.canUseLastFrame }) { video in
                Button {
                    firstFrameVideoID = video.videoId
                    isPickingLastFrame = false
                    Task { await loadLastFrame(videoID: video.videoId) }
                } label: {
                    HStack {
                        AsyncImage(url: video.thumbnailURL) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            default:
                                Rectangle().fill(.quaternary)
                            }
                        }
                        .frame(width: 80, height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text(video.title)
                            .font(.subheadline)
                            .lineLimit(2)
                    }
                }
            }
            .navigationTitle("Use last frame")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private var progressOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text(progressText)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text("You can switch tabs and come back later.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))

                if safetyBlocked {
                    Button("Suggest a safe prompt") {
                        Task { await suggestSafePrompt() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.accentColor)

                    Button("Edit manually") {
                        dismissProgress()
                    }
                    .foregroundStyle(.white)
                }

                if pramptaDenied {
                    VStack(spacing: 8) {
                        Text("PRAMPTA Protection: Generation Declined")
                            .font(.headline)
                            .foregroundStyle(.orange)
                        Text(pramptaDetail)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                        Button("OK") { dismissProgress() }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                    }
                }

                if pramptaConnectRequired {
                    Button("Connect Prampta") {
                        Task { await connectPrampta() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.accentColor)
                }

                if let errorMessage, !safetyBlocked, !pramptaDenied {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(32)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(24)
        }
    }

    // MARK: - Derived values

    private var selectedModel: VideoModel? {
        guard let modelID else { return nil }
        return models.first(where: { $0.id == modelID })
    }

    private var costSeconds: Int {
        guard let model = selectedModel else { return 0 }
        return Int(duration) * Int(model.baseSecondsPerGeneratedSecond)
    }

    private var providerCost: Double {
        guard let model = selectedModel else { return 0 }
        return Double(duration) * (model.costPerSecondUsd ?? 0)
    }

    private var longFormClips: Int {
        let clipLen = selectedModel?.durations.max() ?? 8
        return max(1, Int(ceil(Double(longFormDuration) / Double(clipLen))))
    }

    private var longFormCostSeconds: Int {
        guard let model = selectedModel else { return 0 }
        return longFormClips * Int(model.baseSecondsPerGeneratedSecond) * (selectedModel?.durations.max() ?? 8)
    }

    private var longFormMinutes: Int {
        max(1, longFormDuration / 4)
    }

    private var canGenerate: Bool {
        if mode == .standard {
            return !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && selectedModel != nil
        }
        return !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedModel != nil
    }

    private var generateButtonTitle: String {
        guard let model = selectedModel else { return "select a model" }
        if mode == .longForm {
            return "Generate Long-Form Video"
        }
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "enter a prompt"
        }
        guard let balance = userStore.user?.generationBalance else { return "Generate \(duration)s (\(costSeconds)s consumption)" }
        if balance.total < costSeconds {
            return "add \(costSeconds - balance.total)s to balance"
        }
        return "Generate \(duration)s (\(costSeconds)s consumption)"
    }

    // MARK: - Loading

    private func load() async {
        await userStore.refresh()
        if catalog == nil {
            do {
                let catalog = try await APIClient.shared.fetchGenerationModels()
                self.catalog = catalog
                models = catalog.data.filter { $0.enabled }.sorted {
                    $0.baseSecondsPerGeneratedSecond < $1.baseSecondsPerGeneratedSecond
                }
                if modelID == nil {
                    modelID = models.first?.id
                    syncModelDefaults()
                }
            } catch {
                NSLog("[Create] Models load failed: \(error)")
            }
        }
        if myVideos.isEmpty {
            myVideos = (try? await APIClient.shared.fetchMyVideos())?.data ?? []
        }
    }

    private func syncModelDefaults() {
        guard let model = selectedModel else { return }
        let valid = model.durations.contains(duration) ? duration : model.minDuration
        duration = valid
        if !model.aspectRatios.contains(orientation) {
            orientation = model.aspectRatios.first ?? "16:9"
        }
    }

    // MARK: - First frame

    private func loadFirstFrame(from item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        firstFrameImage = image
        firstFrameVideoID = nil
    }

    private func loadLastFrame(videoID: Int) async {
        do {
            let data = try await APIClient.shared.fetchVideoLastFrame(videoId: videoID)
            firstFrameImage = UIImage(data: data)
            firstFrameVideoID = videoID
        } catch {
            errorMessage = error.localizedDescription
            NSLog("[Create] Last frame failed: \(error)")
        }
    }

    // MARK: - Submission

    private func submit() {
        guard let modelID else { return }
        resetGeneration()
        isSubmitting = true
        progressText = "Submitting..."

        Task {
            do {
                let response: GenerationSubmitResponse
                if mode == .longForm {
                    response = try await APIClient.shared.submitMultiClip(APIClient.MultiClipRequest(
                        prompt: topic,
                        targetDuration: longFormDuration,
                        modelId: modelID,
                        aspectRatio: orientation,
                        transitions: transitions,
                        music: music
                    ))
                } else {
                    let inputImages = makeInputImages()
                    response = try await APIClient.shared.submitGeneration(APIClient.GenerateRequest(
                        prompt: prompt,
                        durationSeconds: duration,
                        aspectRatio: orientation,
                        modelId: modelID,
                        inputImages: inputImages,
                        firstFrameVideoId: firstFrameVideoID,
                        enhancePrompt: enhancePrompt
                    ))
                }
                guard let jobID = Int(response.jobId) else {
                    throw APIError.decodingFailed(NSError(domain: "create", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid job id"]))
                }
                self.jobID = jobID
                isSubmitting = false
                isPolling = true
                progressText = "Job queued (ID: \(jobID)). Polling..."
                prompt = ""
                await poll(jobID: jobID, multiClip: mode == .longForm)
            } catch {
                isSubmitting = false
                errorMessage = error.localizedDescription
                NSLog("[Create] Submit failed: \(error)")
            }
        }
    }

    private func makeInputImages() -> [APIClient.InputImage] {
        guard let firstFrameImage, let data = firstFrameImage.jpegData(compressionQuality: 0.9) else {
            return []
        }
        return [APIClient.InputImage(
            mimeType: "image/jpeg",
            dataBase64: data.base64EncodedString(),
            filename: "first-frame.jpg"
        )]
    }

    private func poll(jobID: Int, multiClip: Bool) async {
        let maxAttempts = multiClip ? 1440 : 120
        for attempt in 0..<maxAttempts {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            do {
                let status = try await APIClient.shared.fetchGenerationStatus(jobId: jobID)
                if status.status == "completed" {
                    isPolling = false
                    progressText = "Done!"
                    await userStore.refresh()
                    if let url = status.resultUrl {
                        openResult(url: url, jobID: jobID)
                    }
                    return
                }
                if status.status == "failed" {
                    isPolling = false
                    if status.isSafetyBlocked {
                        safetyBlocked = true
                        progressText = "This prompt was blocked by the video provider's safety policy."
                        failedPrompts.append(prompt.isEmpty ? topic : prompt)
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
                NSLog("[Create] Poll failed: \(error)")
                if attempt > maxAttempts - 2 {
                    isPolling = false
                    progressText = "Generation timed out"
                    return
                }
            }
        }
        isPolling = false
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
        dismissProgress()
        let watch = VideoPlayerView(videoId: jobID, initialTitle: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            let hosting = UIHostingController(rootView: watch)
            root.present(hosting, animated: true)
        }
    }

    private func suggestSafePrompt() async {
        let current = prompt.isEmpty ? topic : prompt
        do {
            let response = try await APIClient.shared.suggestSafePrompt(
                prompt: current,
                failedPrompts: failedPrompts
            )
            failedPrompts.append(current)
            if mode == .standard {
                prompt = response.suggested
            } else {
                topic = response.suggested
            }
            dismissProgress()
        } catch {
            progressText = "Could not generate a suggestion. Please edit the prompt manually."
            NSLog("[Create] Suggest failed: \(error)")
        }
    }

    private func connectPrampta() async {
        do {
            let response: [String: String] = try await APIClient.shared.get("/api/v1/prampta/connect-url")
            if let url = URL(string: response["connect_url"] ?? "") {
                await UIApplication.shared.open(url)
            }
        } catch {
            progressText = error.localizedDescription
            NSLog("[Create] Prampta connect failed: \(error)")
        }
    }

    private func resetGeneration() {
        jobID = nil
        isPolling = false
        safetyBlocked = false
        pramptaDenied = false
        pramptaConnectRequired = false
        errorMessage = nil
    }

    private func dismissProgress() {
        isPolling = false
        isSubmitting = false
        safetyBlocked = false
        pramptaDenied = false
        pramptaConnectRequired = false
        progressText = ""
    }
}

extension MyVideo {
    var thumbnailURL: URL? {
        guard let thumbnailUrl, !thumbnailUrl.isEmpty else { return nil }
        return URL(string: thumbnailUrl)
    }
}

#Preview {
    CreateView()
}
