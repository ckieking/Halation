import CoreGraphics
import Foundation
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

public enum PhotoLibraryError: Error, Sendable {
    case unauthorized
    case encodingFailed
    case albumCreationFailed
    case saveFailed(Error?)
}

/// Manages saving processed film captures into the dedicated "Halation" album and reading gallery assets.
public final class PhotoLibraryService: @unchecked Sendable {
    public static let albumTitle = "Halation"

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
        let album = try await fetchOrCreateAlbum()

        var createdIdentifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: jpegData, options: nil)
            if let placeholder = request.placeholderForCreatedAsset {
                createdIdentifier = placeholder.localIdentifier
                if let albumChange = PHAssetCollectionChangeRequest(for: album) {
                    albumChange.addAssets([placeholder] as NSArray)
                }
            }
        }

        guard let createdIdentifier else {
            throw PhotoLibraryError.saveFailed(nil)
        }
        return createdIdentifier
    }

    public func fetchHalationAssets() -> [PHAsset] {
        guard let album = findExistingAlbum() else {
            return []
        }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)

        let result = PHAsset.fetchAssets(in: album, options: options)
        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }

    public func deleteAssets(_ assets: [PHAsset]) async throws {
        guard !assets.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }
    }

    private func encodeJPEGData(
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
        let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options)
        return collections.firstObject
    }

    private func fetchOrCreateAlbum() async throws -> PHAssetCollection {
        if let existing = findExistingAlbum() {
            return existing
        }

        var placeholderID: String?
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Self.albumTitle)
            placeholderID = request.placeholderForCreatedAssetCollection.localIdentifier
        }

        guard let placeholderID,
              let created = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [placeholderID], options: nil).firstObject else {
            throw PhotoLibraryError.albumCreationFailed
        }
        return created
    }
}
