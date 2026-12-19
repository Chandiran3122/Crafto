import Combine
import Foundation
import PhotosUI
import SwiftUI
import UIKit

@MainActor
final class SupplyDetailViewModel: ObservableObject {
    /// `nil` once the supply has been deleted.
    @Published private(set) var supply: Supply?
    @Published private(set) var isUpdatingPhoto = false
    @Published var photoError: String?

    private let store: SupplyStore
    private let supplyID: UUID
    private var cancellables = Set<AnyCancellable>()

    init(store: SupplyStore, supplyID: UUID) {
        self.store = store
        self.supplyID = supplyID
        store.$supplies
            .map { supplies in supplies.first { $0.id == supplyID } }
            .sink { [weak self] in self?.supply = $0 }
            .store(in: &cancellables)
    }

    func updatePhoto(from item: PhotosPickerItem?) async {
        guard let item else { return }
        isUpdatingPhoto = true
        photoError = nil
        defer { isUpdatingPhoto = false }

        do {
            guard let rawData = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: rawData) else {
                photoError = "Unable to load the selected image."
                return
            }
            await persistPhoto(image: image)
        } catch {
            photoError = error.localizedDescription
        }
    }

    func uploadPhoto(image: UIImage) async {
        isUpdatingPhoto = true
        photoError = nil
        defer { isUpdatingPhoto = false }
        await persistPhoto(image: image)
    }

    func deletePhoto() async {
        guard var current = supply else { return }
        isUpdatingPhoto = true
        photoError = nil
        defer { isUpdatingPhoto = false }

        current.imageData = nil
        current.imageAssetName = ""
        if !(await store.updateAndSync(current)) {
            photoError = store.errorMessage ?? "Unable to remove the product image."
        }
    }

    func setPhoto(image: UIImage) {
        guard var current = supply,
              let compressed = SupplyFormViewModel.compressedJPEGData(from: image) else {
            photoError = "Unable to process the selected image."
            return
        }
        photoError = nil
        current.imageData = compressed
        current.imageAssetName = nil
        if !store.update(current) {
            photoError = store.errorMessage ?? "Unable to save the product image."
        }
    }

    func removePhoto() {
        guard var current = supply else { return }
        photoError = nil
        current.imageData = nil
        current.imageAssetName = ""
        if !store.update(current) {
            photoError = store.errorMessage ?? "Unable to remove the product image."
        }
    }

    private func persistPhoto(image: UIImage) async {
        guard var current = supply,
              let compressed = SupplyFormViewModel.compressedJPEGData(from: image) else {
            photoError = "Unable to process the selected image."
            return
        }
        current.imageData = compressed
        current.imageAssetName = nil
        if !(await store.updateAndSync(current)) {
            photoError = store.errorMessage ?? "Unable to save the product image."
        }
    }

    func delete() {
        store.delete(id: supplyID)
    }
}
