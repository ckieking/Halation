import Photos
import PhotosUI
import SwiftUI
import UIKit

/// In-app gallery showing photos saved in the Halation album (or authorized photos under Limited Access).
public struct GalleryView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var assets: [PHAsset] = []
    @State private var selectedAsset: PHAsset?
    private let photoLibraryService: PhotoLibraryService
    private let isLimitedAccess: Bool

    private let columns = [
        GridItem(.adaptive(minimum: 108, maximum: 140), spacing: 4)
    ]

    public init(
        photoLibraryService: PhotoLibraryService,
        isLimitedAccess: Bool
    ) {
        self.photoLibraryService = photoLibraryService
        self.isLimitedAccess = isLimitedAccess
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.06, green: 0.06, blue: 0.07)
                    .ignoresSafeArea()

                if assets.isEmpty {
                    ContentUnavailableView(
                        "No Photos Yet",
                        systemImage: "film",
                        description: Text("Captured photos will appear here.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(assets, id: \.localIdentifier) { asset in
                                AssetThumbnailCell(asset: asset)
                                    .onTapGesture {
                                        selectedAsset = asset
                                    }
                            }
                        }
                        .padding(8)
                    }
                }
            }
            .navigationTitle("Halation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }
                if isLimitedAccess {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Manage") {
                            presentLimitedPicker()
                        }
                    }
                }
            }
            .onAppear {
                reloadAssets()
            }
            .sheet(item: $selectedAsset) { asset in
                AssetDetailView(asset: asset) {
                    Task {
                        try? await photoLibraryService.deleteAssets([asset])
                        selectedAsset = nil
                        reloadAssets()
                    }
                }
            }
        }
    }

    private func reloadAssets() {
        assets = photoLibraryService.fetchHalationAssets()
    }

    private func presentLimitedPicker() {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return
        }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: rootVC) { _ in
            Task { @MainActor in
                reloadAssets()
            }
        }
    }
}

extension PHAsset: @retroactive Identifiable {
    public var id: String { localIdentifier }
}

private struct AssetThumbnailCell: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Color.white.opacity(0.06))
            }
        }
        .frame(height: 112)
        .clipped()
        .task(id: asset.localIdentifier) {
            image = await loadImage(targetSize: CGSize(width: 240, height: 240))
        }
    }

    private func loadImage(targetSize: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = true
            var resumed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { img, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded && !resumed {
                    resumed = true
                    continuation.resume(returning: img)
                }
            }
        }
    }
}

private struct AssetDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let asset: PHAsset
    let onDelete: () -> Void
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    ProgressView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .task(id: asset.localIdentifier) {
                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.isNetworkAccessAllowed = true
                image = await withCheckedContinuation { continuation in
                    PHImageManager.default().requestImage(
                        for: asset,
                        targetSize: PHImageManagerMaximumSize,
                        contentMode: .aspectFit,
                        options: options
                    ) { img, _ in
                        continuation.resume(returning: img)
                    }
                }
            }
        }
    }
}
