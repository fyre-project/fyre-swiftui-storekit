#if targetEnvironment(simulator) && !os(watchOS)
import Foundation
import StoreKitTest
import Testing

/// The test store of `Store.storekit`. StoreKit only has one for an app, so these tests run in the app `TestHost` of the Xcode project.
enum TestStore {
    /// In a simulator with version 26, `SKTestSession` of Xcode 27.3 cannot reach its store. It says that the app is not entitled to that.
    static let isThere = if #available(iOS 27, tvOS 27, visionOS 27, *) { true } else { false }

    private final class InThisBundle {}

    /// There is one test store for the whole process. With a new `SKTestSession` in each test, StoreKit did not find the products of the next ones.
    @MainActor private static let session = Result {
        try SKTestSession(contentsOf: #require(Bundle(for: InThisBundle.self).url(forResource: "Store", withExtension: "storekit")))
    }

    /// The test store without a purchase, and without its dialogs.
    ///
    /// Without one, StoreKit would ask the real App Store as soon as a view is on the screen. So this buys something first, which only a test store sells.
    @MainActor
    static func open() async throws -> SKTestSession {
        let store = try session.get()
        store.resetToDefaultState()
        store.disableDialogs = true
        store.clearTransactions()
        try await store.buyProduct(identifier: "coins")
        store.clearTransactions()
        return store
    }
}
#endif
