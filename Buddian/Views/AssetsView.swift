import SwiftUI

struct AssetsView: View {
    @State private var assets: [Asset] = []
    @State private var searchText = ""
    @State private var typeFilter = "All types"
    @State private var isLoading = false
    @State private var showCreate = false
    @State private var editingAsset: Asset?

    private let types = ["All types", "Character", "Place", "Item"]

    var body: some View {
        NavigationStack {
            Group {
                if assets.isEmpty && isLoading {
                    ProgressView("Loading assets...")
                } else {
                    List {
                        Section {
                            Picker("Type", selection: $typeFilter) {
                                ForEach(types, id: \.self) { Text($0) }
                            }
                            .pickerStyle(.segmented)
                        }

                        Section {
                            ForEach(filteredAssets) { asset in
                                Button {
                                    editingAsset = asset
                                } label: {
                                    AssetRow(asset: asset)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Assets")
            .searchable(text: $searchText, prompt: "Search assets...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreate = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .refreshable { await load() }
            .sheet(isPresented: $showCreate) {
                AssetEditorView { Task { await load() } }
            }
            .sheet(item: $editingAsset) { asset in
                AssetDetailView(asset: asset) { Task { await load() } }
            }
            .task { await load() }
        }
    }

    private var filteredAssets: [Asset] {
        var result = assets
        if typeFilter != "All types" {
            result = result.filter { $0.type.localizedCaseInsensitiveContains(typeFilter) }
        }
        if !searchText.isEmpty {
            result = result.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.description.localizedCaseInsensitiveContains(searchText)
            }
        }
        return result
    }

    private func load() async {
        isLoading = true
        do {
            assets = try await APIClient.shared.fetchAssets().data
        } catch {
            NSLog("[Assets] Load failed: \(error)")
        }
        isLoading = false
    }
}

private struct AssetRow: View {
    let asset: Asset

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(asset.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(asset.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Label(typeLabel, systemImage: typeIcon)
                        .font(.caption2)
                    if let date = asset.createdAtDate {
                        Text("· \(date, style: .date)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if asset.isPublic {
                        Label("Public", systemImage: "globe")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var typeLabel: String {
        asset.type.capitalized
    }

    private var typeIcon: String {
        switch asset.type {
        case "character": return "person.crop.circle"
        case "place": return "mappin.circle"
        case "item": return "shippingbox"
        default: return "square"
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let url = asset.referenceImageURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            Rectangle()
                .fill(.quaternary)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    Image(systemName: "paintpalette")
                        .foregroundStyle(.secondary)
                }
        }
    }
}

private struct AssetEditorView: View {
    let onSaved: () -> Void

    @State private var name = ""
    @State private var assetType = "character"
    @State private var description = ""
    @State private var enhancePrompt = true
    @State private var isSaving = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Name", text: $name)
                }

                Section("Type") {
                    Picker("Type", selection: $assetType) {
                        Text("Character").tag("character")
                        Text("Place").tag("place")
                        Text("Item").tag("item")
                    }
                    .pickerStyle(.segmented)
                }

                Section("Description") {
                    TextEditor(text: $description)
                        .frame(minHeight: 100)
                    Toggle("Enhance description with AI (recommended)", isOn: $enhancePrompt)
                        .tint(Color.accentColor)
                }

                Section {
                    PrimaryButton(
                        title: name.trimmingCharacters(in: .whitespaces).isEmpty || description.trimmingCharacters(in: .whitespaces).isEmpty
                            ? "Enter name and description first"
                            : "Create",
                        action: { Task { await save() } },
                        isDisabled: isSaving || name.trimmingCharacters(in: .whitespaces).isEmpty || description.trimmingCharacters(in: .whitespaces).isEmpty
                    )
                }
            }
            .navigationTitle("New Asset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        do {
            _ = try await APIClient.shared.createAsset(
                name: name.trimmingCharacters(in: .whitespaces),
                assetType: assetType,
                description: description.trimmingCharacters(in: .whitespaces),
                enhancePrompt: enhancePrompt
            )
            onSaved()
            dismiss()
        } catch {
            NSLog("[Assets] Create failed: \(error)")
        }
        isSaving = false
    }
}

private struct AssetDetailView: View {
    let asset: Asset
    let onChanged: () -> Void

    @State private var name: String
    @State private var description: String
    @State private var isEditing = false
    @State private var isWorking = false
    @State private var showDeleteConfirm = false

    @Environment(\.dismiss) private var dismiss

    init(asset: Asset, onChanged: @escaping () -> Void) {
        self.asset = asset
        self.onChanged = onChanged
        _name = State(initialValue: asset.name)
        _description = State(initialValue: asset.description)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let url = asset.referenceImageURL {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFit()
                            default:
                                Rectangle().fill(.quaternary).frame(height: 200)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if isEditing {
                        TextField("Name", text: $name)
                            .font(.title3)
                            .fontWeight(.bold)
                        TextEditor(text: $description)
                            .frame(minHeight: 120)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(.quaternary)
                            )
                    } else {
                        Text(name)
                            .font(.title3)
                            .fontWeight(.bold)
                        Text(description)
                            .font(.body)
                    }

                    HStack {
                        Text("Type")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(asset.type.capitalized)
                            .font(.subheadline)
                    }

                    if let date = asset.createdAtDate {
                        HStack {
                            Text("Created")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(date, style: .date)
                                .font(.subheadline)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Asset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if isEditing {
                        Button("Save") { Task { await save() } }
                            .disabled(isWorking)
                    } else {
                        Button("Edit") { isEditing = true }
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        if isEditing {
                            isEditing = false
                            name = asset.name
                            description = asset.description
                        } else {
                            dismiss()
                        }
                    }
                }
            }
            .alert("Delete Asset?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) { Task { await delete() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone.")
            }
            .safeAreaInset(edge: .bottom) {
                if !isEditing {
                    HStack {
                        Button {
                            Task { await toggleVisibility() }
                        } label: {
                            Label(asset.isPublic ? "Make Private" : "Make Public",
                                  systemImage: asset.isPublic ? "lock" : "globe")
                        }
                        .buttonStyle(.bordered)
                        .disabled(isWorking)

                        Spacer()

                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .disabled(isWorking)
                    }
                    .padding()
                    .background(.bar)
                }
            }
        }
    }

    private func save() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.updateAsset(
                assetId: asset.id,
                name: name.trimmingCharacters(in: .whitespaces),
                description: description.trimmingCharacters(in: .whitespaces)
            )
            onChanged()
            isEditing = false
        } catch {
            NSLog("[Assets] Update failed: \(error)")
        }
        isWorking = false
    }

    private func toggleVisibility() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.updateAsset(
                assetId: asset.id,
                visibility: asset.isPublic ? "private" : "public"
            )
            onChanged()
        } catch {
            NSLog("[Assets] Visibility failed: \(error)")
        }
        isWorking = false
    }

    private func delete() async {
        isWorking = true
        do {
            _ = try await APIClient.shared.deleteAsset(assetId: asset.id)
            onChanged()
            dismiss()
        } catch {
            NSLog("[Assets] Delete failed: \(error)")
        }
        isWorking = false
    }
}

extension Asset {
    var createdAtDate: Date? {
        guard let createdAt else { return nil }
        return ISO8601DateFormatter().date(from: createdAt)
    }

    var referenceImageURL: URL? {
        guard let referenceImageUrl, !referenceImageUrl.isEmpty else { return nil }
        return APIClient.resolvedURL(referenceImageUrl)
    }
}

#Preview {
    AssetsView()
}
