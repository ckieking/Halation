import os
import Photos
import PhotosUI
import SwiftUI
import UIKit

private struct SelectedAssetItem: Identifiable {
    let id: String
    let asset: PHAsset

    init(_ asset: PHAsset) {
        self.id = asset.localIdentifier
        self.asset = asset
    }
}

/// In-app gallery showing photos saved in the Halation album (or authorized photos under Limited Access).
public struct GalleryView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var assets: [PHAsset] = []
    @State private var selectedItem: SelectedAssetItem?
    @State private var deleteErrorMessage: String?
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
                                        selectedItem = SelectedAssetItem(asset)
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
            .sheet(item: $selectedItem) { item in
                AssetDetailView(asset: item.asset) {
                    do {
                        try await photoLibraryService.deleteAssets([item.asset])
                        selectedItem = nil
                        reloadAssets()
                    } catch {
                        deleteErrorMessage = error.localizedDescription
                    }
                }
                .alert("Delete Failed", isPresented: Binding(
                    get: { deleteErrorMessage != nil },
                    set: { if !$0 { deleteErrorMessage = nil } }
                )) {
                    Button("OK", role: .cancel) { deleteErrorMessage = nil }
                } message: {
                    Text(deleteErrorMessage ?? "")
                }
            }
        }
    }

    private func reloadAssets() {
        assets = photoLibraryService.fetchHalationAssets()
    }

    private func presentLimitedPicker() {
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
        guard let rootVC = activeScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return
        }
        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: topVC) { _ in
            Task { @MainActor in
                reloadAssets()
            }
        }
    }
}

private enum PhotoAssetImageLoader {
    private struct RequestState {
        var continuation: CheckedContinuation<UIImage?, Never>?
        var requestID: PHImageRequestID = PHInvalidImageRequestID
        var isFinished = false
    }

    static func loadImage(
        for asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode,
        deliveryMode: PHImageRequestOptionsDeliveryMode
    ) async -> UIImage? {
        let stateLock = OSAllocatedUnfairLock<RequestState>(initialState: RequestState())

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let shouldProceed = stateLock.withLock { state -> Bool in
                    if state.isFinished || Task.isCancelled {
                        state.isFinished = true
                        return false
                    }
                    state.continuation = continuation
                    return true
                }

                guard shouldProceed else {
                    continuation.resume(returning: nil)
                    return
                }

                let options = PHImageRequestOptions()
                options.deliveryMode = deliveryMode
                options.resizeMode = (deliveryMode == .highQualityFormat) ? .exact : .fast
                options.isNetworkAccessAllowed = true

                let reqID = PHImageManager.default().requestImage(
                    for: asset,
                    targetSize: targetSize,
                    contentMode: contentMode,
                    options: options
                ) { img, info in
                    let isCancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                    let hasError = info?[PHImageErrorKey] != nil
                    let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false

                    if isDegraded && !isCancelled && !hasError {
                        return
                    }

                    let pending = stateLock.withLock { state -> CheckedContinuation<UIImage?, Never>? in
                        guard !state.isFinished else { return nil }
                        state.isFinished = true
                        let cont = state.continuation
                        state.continuation = nil
                        return cont
                    }
                    pending?.resume(returning: (isCancelled || hasError) ? nil : img)
                }

                let cancelNow = stateLock.withLock { state -> (Bool, CheckedContinuation<UIImage?, Never>?) in
                    state.requestID = reqID
                    if Task.isCancelled && !state.isFinished {
                        state.isFinished = true
                        let cont = state.continuation
                        state.continuation = nil
                        return (true, cont)
                    }
                    return (false, nil)
                }
                if cancelNow.0 {
                    PHImageManager.default().cancelImageRequest(reqID)
                    cancelNow.1?.resume(returning: nil)
                }
            }
        } onCancel: {
            let cancelState = stateLock.withLock { state -> (PHImageRequestID, CheckedContinuation<UIImage?, Never>?) in
                let id = state.requestID
                guard !state.isFinished else {
                    return (id, nil)
                }
                state.isFinished = true
                let cont = state.continuation
                state.continuation = nil
                return (id, cont)
            }
            if cancelState.0 != PHInvalidImageRequestID {
                PHImageManager.default().cancelImageRequest(cancelState.0)
            }
            cancelState.1?.resume(returning: nil)
        }
    }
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
            image = await PhotoAssetImageLoader.loadImage(
                for: asset,
                targetSize: CGSize(width: 240, height: 240),
                contentMode: .aspectFill,
                deliveryMode: .opportunistic
            )
        }
    }
}

private struct AssetDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let asset: PHAsset
    let onDelete: () async -> Void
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
                        Task { await onDelete() }
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .task(id: asset.localIdentifier) {
                image = await PhotoAssetImageLoader.loadImage(
                    for: asset,
                    targetSize: CGSize(width: 1600, height: 1600),
                    contentMode: .aspectFit,
                    deliveryMode: .highQualityFormat
                )
            }
        }
    }
}
