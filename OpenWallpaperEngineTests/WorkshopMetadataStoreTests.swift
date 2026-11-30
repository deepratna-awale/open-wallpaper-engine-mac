import XCTest
@testable import OpenWallpaperEngine

/// The Workshop items a response listed are kept in a file, not in the defaults.
final class WorkshopMetadataStoreTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private let suite = "WorkshopMetadataStoreTests"

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func item(_ id: String) -> WorkshopItem {
        WorkshopItem(id: id, title: "Item \(id)", previewURL: nil, tags: [], subscriptions: 0, fileSize: 0,
                     creatorAppId: nil, creatorId: "7", description: nil, votesUp: 0, votesDown: 0, timeUpdated: 42)
    }

    func testSavedItemsReadBackFromTheFile() throws {
        let file = directory.appending(path: "WorkshopMetadata.json")
        let store = WorkshopMetadataStore(file: file, defaults: defaults)
        store.save([item("1"), item("2")])
        store.flush()
        XCTAssertEqual(store.item(for: "1")?.title, "Item 1")

        let reopened = WorkshopMetadataStore(file: file, defaults: defaults)
        XCTAssertEqual(reopened.item(for: "2")?.timeUpdated, 42)
        XCTAssertNil(defaults.object(forKey: WorkshopMetadataStore.legacyDefaultsKey))
    }

    func testTheItemsLeaveTheDefaults() {
        defaults.set(Data("{}".utf8), forKey: WorkshopMetadataStore.legacyDefaultsKey)
        _ = WorkshopMetadataStore(file: directory.appending(path: "WorkshopMetadata.json"), defaults: defaults)
        XCTAssertNil(defaults.object(forKey: WorkshopMetadataStore.legacyDefaultsKey))
    }
}
