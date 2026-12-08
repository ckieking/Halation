import CoreGraphics
import Foundation
import ImageIO
import os
import Photos
import UniformTypeIdentifiers

public enum PhotoLibraryError: Error, Sendable {
    case unauthorized
    case encodingFailed
    case albumCreationFailed
    case saveFailed(Error?)
}

/// Manages saving processed film captures into the dedicated "Halation" album (when full access is granted)
/// and reading/deleting gallery assets with Limited Photo Library support.
public final class PhotoLibraryService: @unchecked Sendable {
    public static let albumTitle = "Halation"

    private let albumStateLock = OSAllocatedUnfairLock<Task<PHAssetCollection, Error>?>(initialState: nil)

    public init() {}

    public func saveProcessedImage(
        _ cgImage: CGImage,
        orientation: CGImagePropertyOrientation = .up
    ) async throws -> String {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else {
            throw PhotoLibraryError.unauthorized
        }

        let jpegData = try encodeJPEGData(cgImage: cgImage, orientation: orientation)

        // Custom album creation and membership are only permitted under full authorization.
        let targetAlbum: PHAssetCollection? = if status == .authorized {
            try await fetchOrCreateAlbum()
        } else {
            nil
        }

        let identifierBox = OSAllocatedUnfairLock<String?>(initialState: nil)
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHPhotoLibrary.shared().performChanges({
                    let request = PHAssetCreationRequest.forAsset()
                    request.addResource(with: .photo, data: jpegData, options: nil)
                    if let placeholder = request.placeholderForCreatedAsset {
                        let localID = placeholder.localIdentifier
                        identifierBox.withLock { $0 = localID }
                        if let targetAlbum,
                           let albumChange = PHAssetCollectionChangeRequest(for: targetAlbum) {
                            albumChange.addAssets([placeholder] as NSArray)
                        }
                    }
                }, completionHandler: { success, error in
                    if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: PhotoLibraryError.saveFailed(error))
                    }
                })
            }
        } catch let libError as PhotoLibraryError {
            throw libError
        } catch {
            throw PhotoLibraryError.saveFailed(error)
        }

        guard let createdIdentifier = identifierBox.withLock({ $0 }) else {
            throw PhotoLibraryError.saveFailed(nil)
        }
        return createdIdentifier
    }

    public func fetchHalationAssets() -> [PHAsset] {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)

        let result: PHFetchResult<PHAsset>
        switch status {
        case .authorized:
            guard let album = findExistingAlbum() else {
                return []
            }
            result = PHAsset.fetchAssets(in: album, options: options)
        case .limited:
            result = PHAsset.fetchAssets(with: .image, options: options)
        default:
            return []
        }

        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }

    public func deleteAssets(_ assets: [PHAsset]) async throws {
        guard !assets.isEmpty else { return }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else {
            throw PhotoLibraryError.unauthorized
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }, completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: PhotoLibraryError.saveFailed(error))
                }
            })
        }
    }

    func encodeJPEGData(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation
    ) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw PhotoLibraryError.encodingFailed
        }

        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.94,
            kCGImagePropertyOrientation: orientation.rawValue
        ]
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw PhotoLibraryError.encodingFailed
        }
        return data as Data
    }

    private func findExistingAlbum() -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", Self.albumTitle)
        let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options)
        return collections.firstObject
    }

    private func fetchOrCreateAlbum() async throws -> PHAssetCollection {
        if let existing = findExistingAlbum() {
            return existing
        }

        let task: Task<PHAssetCollection, Error> = albumStateLock.withLock { current in
            if let existingTask = current {
                return existingTask
            }
            let created = Task<PHAssetCollection, Error> {
                defer {
                    albumStateLock.withLock { $0 = nil }
                }
                if let existing = findExistingAlbum() {
                    return existing
                }

                let placeholderBox = OSAllocatedUnfairLock<String?>(initialState: nil)
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    PHPhotoLibrary.shared().performChanges({
                        let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Self.albumTitle)
                        let id = request.placeholderForCreatedAssetCollection.localIdentifier
                        placeholderBox.withLock { $0 = id }
                    }, completionHandler: { success, error in
                        if success {
                            continuation.resume()
                        } else {
                            continuation.resume(throwing: error ?? PhotoLibraryError.albumCreationFailed)
                        }
                    })
                }

                guard let placeholderID = placeholderBox.withLock({ $0 }),
                      let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [placeholderID], options: nil).firstObject else {
                    throw PhotoLibraryError.albumCreationFailed
                }
                return album
            }
            current = created
            return created
        }

        return try await task.value
    }
}
