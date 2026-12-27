#if !os(watchOS)
import FyreCraneMock
import FyreStoreKit
import FyreSwiftUI
import FyreTestSupport
import StoreKit
import Testing

/// The Swift code of the README.
@MainActor
@Suite("Samples", .oneAtATime)
struct SampleTests {
    @MainActor
    private final class Library {
        private(set) var products: Set<String> = []

        func unlock(_ product: String) { products.insert(product) }
        func lock(_ product: String) { products.remove(product) }

        /// The app calls this when it starts.
        func listen() async {
            for await case .verified(let transaction) in Transaction.updates {
                // A transaction also comes again when the user gets the money back.
                if transaction.revocationDate == nil { unlock(transaction.productID) } else { lock(transaction.productID) }
                await transaction.finish()
            }
        }
    }

    private static let library = Library()

    private static func makeEngine(_ host: LocalVMLMockHost) -> FyreEngine {
        let registry = FyreElementRegistry.standard()
        registry.registerStoreViews { product, result in
            // The signature of a verified transaction is right.
            guard case .success(.success(.verified(let transaction))) = result else { return }
            library.unlock(product.id)
            await transaction.finish()
        }
        let engine = FyreEngine(host: host, registry: registry)
        return engine
    }

    @Test("The app of the README has the elements")
    func quickStart() async {
        let engine = Self.makeEngine(LocalVMLMockHost())
        #expect(engine.registry.registeredElementNames.isSuperset(of: ["ProductView", "StoreView", "SubscriptionStoreView"]))
        await engine.shutdown()
    }
}
#endif
