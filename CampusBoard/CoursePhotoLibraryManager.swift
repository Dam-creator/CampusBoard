import Photos
import UIKit
import os

final class CoursePhotoLibraryManager: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    static func albumTitle(courseName: String, kind: CoursePhotoKind) -> String {
        "校园信息台 · \(courseName) · \(kind.albumSuffix)"
    }

    private let imageManager = PHCachingImageManager()
    private let callback = OSAllocatedUnfairLock<(@Sendable () -> Void)?>(initialState: nil)
    var onLibraryChanged: (@Sendable () -> Void)? {
        get { callback.withLock { $0 } }
        set { callback.withLock { $0 = newValue } }
    }

    // A registered observer must never keep the manager alive until unregister.
    private final class Observer: NSObject, PHPhotoLibraryChangeObserver {
        weak var owner: CoursePhotoLibraryManager?
        init(_ owner: CoursePhotoLibraryManager) { self.owner = owner }
        func photoLibraryDidChange(_ changeInstance: PHChange) {
            owner?.photoLibraryDidChange(changeInstance)
        }
    }

    private let registration = OSAllocatedUnfairLock<Observer?>(uncheckedState: nil)

    func startObserving() {
        guard canRead else { return }
        registration.withLockUnchecked { observer in
            guard observer == nil else { return }
            let token = Observer(self)
            PHPhotoLibrary.shared().register(token)
            observer = token
        }
    }

    func stopObserving() {
        registration.withLockUnchecked { observer in
            guard let token = observer else { return }
            PHPhotoLibrary.shared().unregisterChangeObserver(token)
            observer = nil
        }
    }

    deinit { stopObserving() }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onLibraryChanged?()
    }

    func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    var canRead: Bool {
        let status = authorizationStatus()
        return status == .authorized || status == .limited
    }

    func requestReadWriteAuthorization() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return false }
        startObserving()
        return true
    }

    private enum LibraryError: LocalizedError {
        case unavailable, cannotEdit, missingAsset

        var errorDescription: String? {
            switch self {
            case .unavailable: return "无法访问课程相册，请检查照片访问权限。"
            case .cannotEdit: return "无法修改这个相册，请检查照片访问权限。"
            case .missingAsset: return "无法访问这张照片，请检查它是否仍在照片图库中。"
            }
        }
    }

    private static func album(id: String) -> PHAssetCollection? {
        let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
        guard album?.assetCollectionSubtype == .albumRegular else { return nil }
        return album
    }

    private static func findAlbum(id: String?, title: String) -> PHAssetCollection? {
        if let id, let saved = album(id: id) { return saved }
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        for index in 0..<albums.count {
            let album = albums.object(at: index)
            if album.localizedTitle == title { return album }
        }
        return nil
    }

    // Never capture a mutable local in PhotoKit's change block. Publish the result
    // only after PhotoKit confirms that the entire transaction committed.
    private static func change(_ body: @escaping @Sendable () -> String?) async throws -> String {
        let result = OSAllocatedUnfairLock<String?>(initialState: nil)
        try await PHPhotoLibrary.shared().performChanges {
            let identifier = body()
            result.withLock { $0 = identifier }
        }
        guard let identifier = result.withLock({ $0 }) else { throw LibraryError.cannotEdit }
        return identifier
    }

    private actor AlbumCreator {
        private var pending: [String: Task<String, Error>] = [:]

        func resolve(id: String?, title: String) async throws -> String {
            if let album = findAlbum(id: id, title: title) { return album.localIdentifier }
            if let task = pending[title] { return try await task.value }
            let task = Task {
                try await change {
                    let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
                    return request.placeholderForCreatedAssetCollection.localIdentifier
                }
            }
            pending[title] = task
            defer { pending[title] = nil }
            return try await task.value
        }
    }

    private static let creator = AlbumCreator()

    func ensureAlbum(courseName: String, kind: CoursePhotoKind, savedAlbumId: String?) async throws -> String {
        guard canRead else { throw LibraryError.unavailable }
        return try await Self.creator.resolve(id: savedAlbumId, title: Self.albumTitle(courseName: courseName, kind: kind))
    }

    func saveCapturedImage(_ image: UIImage, courseName: String, kind: CoursePhotoKind,
                           savedAlbumId: String?) async throws -> (assetId: String, albumId: String) {
        let id = try await ensureAlbum(courseName: courseName, kind: kind, savedAlbumId: savedAlbumId)
        guard let album = Self.album(id: id), album.canPerform(.addContent) else { throw LibraryError.cannotEdit }
        let assetId = try await Self.change {
            guard let edit = PHAssetCollectionChangeRequest(for: album),
                  let asset = PHAssetChangeRequest.creationRequestForAsset(from: image).placeholderForCreatedAsset
            else { return nil }
            edit.addAssets([asset] as NSArray)
            return asset.localIdentifier
        }
        return (assetId, id)
    }

    private static func images(_ ids: [String]) -> [PHAsset] {
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        return (0..<fetched.count).map { fetched.object(at: $0) }.filter { $0.mediaType == .image }
    }

    func attachExistingAssets(assetIds: [String], courseName: String, kind: CoursePhotoKind,
                              savedAlbumId: String?) async throws -> (attachedIds: [String], albumId: String) {
        let id = try await ensureAlbum(courseName: courseName, kind: kind, savedAlbumId: savedAlbumId)
        guard let album = Self.album(id: id) else { throw LibraryError.unavailable }
        let assets = Self.images(Array(Set(assetIds)))
        let current = PHAsset.fetchAssets(in: album, options: nil)
        let existing = Set((0..<current.count).map { current.object(at: $0).localIdentifier })
        let toAdd = assets.filter { !existing.contains($0.localIdentifier) }
        if !toAdd.isEmpty {
            guard album.canPerform(.addContent) else { throw LibraryError.cannotEdit }
            _ = try await Self.change {
                guard let edit = PHAssetCollectionChangeRequest(for: album) else { return nil }
                edit.addAssets(toAdd as NSArray)
                return id
            }
        }
        return (assets.map(\.localIdentifier), id)
    }

    func removeFromAlbum(assetId: String, albumId: String) async throws {
        guard canRead, let album = Self.album(id: albumId) else { throw LibraryError.unavailable }
        guard let asset = Self.images([assetId]).first else { throw LibraryError.missingAsset }
        guard album.canPerform(.removeContent) else { throw LibraryError.cannotEdit }
        _ = try await Self.change {
            guard let edit = PHAssetCollectionChangeRequest(for: album) else { return nil }
            edit.removeAssets([asset] as NSArray)
            return albumId
        }
    }

    func deleteFromSystemLibrary(assetId: String) async throws {
        guard canRead, let asset = Self.images([assetId]).first else { throw LibraryError.missingAsset }
        guard asset.canPerform(.delete) else { throw LibraryError.cannotEdit }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        }
    }

    typealias AlbumAsset = (assetId: String, creationDate: Date)

    private func assets(in album: PHAssetCollection) -> [AlbumAsset] {
        let options = PHFetchOptions()
        options.includeHiddenAssets = true
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        let result = PHAsset.fetchAssets(in: album, options: options)
        return (0..<result.count).map {
            let asset = result.object(at: $0)
            return (asset.localIdentifier, asset.creationDate ?? asset.modificationDate ?? .now)
        }
    }

    func fetchAlbumAssets(albumId: String) -> [AlbumAsset] {
        guard canRead, let album = Self.album(id: albumId) else { return [] }
        return assets(in: album)
    }

    // A missing/inaccessible collection isn't a snapshot of an empty album.
    func snapshot(courseName: String, kind: CoursePhotoKind, savedAlbumId: String?) async throws
        -> (albumId: String, assets: [AlbumAsset])? {
        guard canRead, PHPhotoLibrary.shared().unavailabilityReason == nil else { throw LibraryError.unavailable }
        let title = Self.albumTitle(courseName: courseName, kind: kind)
        guard let album = Self.findAlbum(id: savedAlbumId, title: title) else { return nil }
        return (album.localIdentifier, assets(in: album))
    }

    func creationDates(for ids: [String]) async -> [String: Date] {
        var dates = [String: Date]()
        for asset in Self.images(ids) { dates[asset.localIdentifier] = asset.creationDate }
        return dates
    }

    func assetExists(_ assetId: String) -> Bool {
        canRead && PHAsset.fetchAssets(withLocalIdentifiers: [assetId], options: nil).count > 0
    }

    private final class ImageRequest: Sendable {
        private struct State: Sendable {
            var continuation: CheckedContinuation<UIImage?, Never>?
            var requestId = PHInvalidImageRequestID
            var finished = false
        }
        private let state = OSAllocatedUnfairLock(initialState: State())

        func install(_ continuation: CheckedContinuation<UIImage?, Never>) -> Bool {
            state.withLock {
                guard !$0.finished else { return false }
                $0.continuation = continuation
                return true
            }
        }

        func setID(_ id: PHImageRequestID, manager: PHImageManager) {
            guard id != PHInvalidImageRequestID else { finish(nil); return }
            let finished = state.withLock {
                $0.requestId = id
                return $0.finished
            }
            // Cancellation or a synchronous callback can precede requestImage's return.
            if finished { manager.cancelImageRequest(id) }
        }

        func finish(_ image: UIImage?, cancelling manager: PHImageManager? = nil) {
            let previous = state.withLock { state -> State? in
                guard !state.finished else { return nil }
                let previous = state
                state.finished = true
                state.continuation = nil
                return previous
            }
            guard let previous else { return }
            if previous.requestId != PHInvalidImageRequestID { manager?.cancelImageRequest(previous.requestId) }
            previous.continuation?.resume(returning: image)
        }
    }

    func loadImage(assetId: String, targetSize: CGSize,
                   contentMode: PHImageContentMode = .aspectFill) async -> UIImage? {
        guard !Task.isCancelled, canRead, let asset = Self.images([assetId]).first else { return nil }
        let request = ImageRequest()
        let manager = imageManager
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard request.install(continuation) else {
                    continuation.resume(returning: nil)
                    return
                }
                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.isNetworkAccessAllowed = true
                options.resizeMode = max(targetSize.width, targetSize.height) > 1024 ? .exact : .fast
                let id = manager.requestImage(for: asset, targetSize: targetSize, contentMode: contentMode,
                                              options: options) { image, info in
                    if info?[PHImageCancelledKey] as? Bool == true || info?[PHImageErrorKey] != nil {
                        request.finish(nil)
                    } else if info?[PHImageResultIsDegradedKey] as? Bool == true {
                        // Give a final result priority, but don't hang on a lone degraded callback.
                        DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                            request.finish(image, cancelling: manager)
                        }
                    } else {
                        request.finish(image)
                    }
                }
                request.setID(id, manager: manager)
            }
        } onCancel: {
            request.finish(nil, cancelling: manager)
        }
    }
}
