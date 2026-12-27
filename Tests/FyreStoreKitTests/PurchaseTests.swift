#if targetEnvironment(simulator) && !os(watchOS)
import Foundation
import StoreKit
import StoreKitTest
import SwiftUI
import Synchronization
import Testing
import FyreBridge
import FyreCraneMock
@testable import FyreStoreKit
import FyreSwiftUI
import FyreTestSupport

/// Buys something in a page and in the same views of StoreKit, in the test store.
@MainActor
@Suite("Purchases", .oneAtATime, .enabled(if: TestStore.isThere))
struct PurchaseTests {
    /// What the buttons of StoreKit do. A test cannot press them in a simulator, so it gives the views these styles.
    private final class Buttons {
        var buy: [String: () -> Void] = [:]
        /// What StoreKit says about a product until it is there.
        var state = ""
    }

    private struct ProductButtons: ProductViewStyle {
        let buttons: Buttons

        func makeBody(configuration: Configuration) -> some View {
            if let product = configuration.product {
                Text(product.displayName).onAppear { buttons.buy[product.id] = configuration.purchase }
            } else {
                Text("No product").task(id: "\(configuration.state)") { buttons.state = "\(configuration.state)" }
            }
        }
    }

    private struct SubscriptionButtons: SubscriptionStoreControlStyle {
        let buttons: Buttons

        func makeBody(configuration: Configuration) -> some View {
            ForEach(configuration.options) { option in
                Text(option.displayName).onAppear { buttons.buy[option.id] = { option.subscribe() } }
            }
        }
    }

    /// How a purchase can end.
    enum Ending: String, CaseIterable {
        case success, userCancelled, pending, failure, unverified

        /// What the page hears.
        var result: String { self == .unverified ? "failure" : rawValue }

        @MainActor
        func prepare(_ store: SKTestSession) async throws {
            switch self {
            case .success: break
            case .userCancelled: try await store.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
            case .pending: store.askToBuyEnabled = true
            case .failure: try await store.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
            case .unverified: try await store.setSimulatedError(.verification(.invalidSignature), forAPI: .verification)
            }
        }
    }

    /// What the app gets from StoreKit, in words.
    private static func words(_ product: Product, _ result: Result<Product.PurchaseResult, any Error>) -> String {
        switch result {
        case .success(.success(.verified(let transaction))): "app \(product.id) success \(transaction.productID)"
        case .success(.success(.unverified(let transaction, _))): "app \(product.id) unverified \(transaction.productID)"
        case .success(.userCancelled): "app \(product.id) userCancelled"
        case .success(.pending): "app \(product.id) pending"
        case .success: "app \(product.id) something new"
        case .failure: "app \(product.id) failure"
        }
    }

    private static func unfinished() async -> [String] {
        var products: [String] = []
        for await transaction in Transaction.unfinished { products.append(transaction.unsafePayloadValue.productID) }
        return products
    }

    /// Shows `view`, buys something there, and closes the window again. `leave` does something while the purchase is on its way.
    private func buy(_ product: String, in view: some View, until isDone: @escaping @MainActor () -> Bool, leave: (@MainActor () async -> Void)? = nil) async {
        let buttons = Buttons()
        let window = HostedWindow(
            view.productViewStyle(ProductButtons(buttons: buttons)).subscriptionStoreControlStyle(SubscriptionButtons(buttons: buttons)), size: StorePage.size
        )
        let isThere = await waitUntil { buttons.buy[product] != nil }
        #expect(isThere, "\(buttons.buy.keys) \(buttons.state)")
        buttons.buy[product]?()
        await leave?()
        #expect(await waitUntil(condition: isDone))
        window.close()
    }

    @Test("The app gets each purchase as without a page, and then the page hears once how it ended", arguments: Ending.allCases)
    func purchase(ending: Ending) async throws {
        let store = try await TestStore.open()
        try await ending.prepare(store)
        let stock = Record()
        await buy("coins", in: ProductView(id: "coins").onInAppPurchaseCompletion { stock.add(Self.words($0, $1)) }, until: { !stock.all.isEmpty })
        let expected = await Self.unfinished()

        store.clearTransactions()
        let record = Record()
        let session = try await StorePage(
            "<VStack style='onInAppPurchaseStart(perform: started); onInAppPurchaseCompletion(perform: ended)'><ProductView id='coins'/></VStack>",
            StorePage.registry { product, result in
                record.add(Self.words(product, result))
                // The page waits for the app.
                for _ in 0..<20 { await Task.yield() }
                record.add("app is done")
            }, record
        ).session
        await buy("coins", in: FyreView(session: session), until: { record.all.contains { $0.hasPrefix("page ended") } })
        // Whatever came a second time would come before this.
        session.dispatchCustomEvent(try #require(session.store.root).id, name: "last")
        #expect(await waitUntil { record.all.contains { $0.hasPrefix("page last") } })
        #expect(record.all.filter { !$0.hasPrefix("page last") } == [
            "page started productID=coins", try #require(stock.all.first), "app is done", "page ended productID=coins result=\(ending.result)",
        ])
        // Only the app can finish it.
        #expect(await Self.unfinished() == expected)
        await session.engine.shutdown()
    }

    /// A store shows something else until the products are there.
    private static let patience = Duration.seconds(1)

    @Test("A product, a store and the choices of a subscription look as in Swift, with what a page puts into them")
    func pictures() async throws {
        _ = try await TestStore.open()
        let registry = StorePage.registry()
        try await expectMatch(
            "<ProductView id='coins' style='productViewStyle(.regular); productDescription(.hidden)'><Image systemName='star'/></ProductView>",
            registry: registry, size: StorePage.size, patience: Self.patience
        ) {
            ProductView(id: "coins") { Image(systemName: "star") }.productViewStyle(.regular).productDescription(.hidden)
        }
        try await expectMatch(
            "<StoreView ids='coins,everything' style='storeButton(.visible, for: .restorePurchases, .policies)'><Text>New</Text></StoreView>",
            registry: registry, size: StorePage.size, patience: Self.patience
        ) {
            StoreView(ids: ["coins", "everything"]) { _ in Text("New") }.storeButton(.visible, for: .restorePurchases, .policies)
        }
        try await expectMatch(
            """
            <VStack style="subscriptionStoreControlStyle(.buttons); subscriptionStoreControlIcon(icon: :star)">
                <Image template="star" systemName="star"/>
                <SubscriptionStoreView groupID="21439203"><Text style="font(.title)">Read everything</Text></SubscriptionStoreView>
            </VStack>
            """,
            registry: registry, size: StorePage.size, patience: Self.patience
        ) {
            VStack { SubscriptionStoreView(groupID: "21439203") { Text("Read everything").font(.title) } }
                .subscriptionStoreControlStyle(.buttons).subscriptionStoreControlIcon { _, _ in Image(systemName: "star") }
        }
    }

    #if !os(tvOS)
    @Test("The choices of a subscription stand and look as the page says")
    func choices() async throws {
        _ = try await TestStore.open()
        let registry = StorePage.registry()
        try await expectMatch(
            """
            <SubscriptionStoreView productIDs="yearly,monthly" style="subscriptionStoreControlStyle(.pagedPicker, placement: .bottomBar);
                subscriptionStoreButtonLabel(.multiline.price); subscriptionStorePickerItemBackground(.yellow, in: .rect(cornerRadius: 4))"/>
            """,
            registry: registry, size: StorePage.size, patience: Self.patience
        ) {
            SubscriptionStoreView(productIDs: ["yearly", "monthly"]).subscriptionStoreControlStyle(.pagedPicker, placement: .bottomBar)
                .subscriptionStoreButtonLabel(.multiline.price).subscriptionStorePickerItemBackground(.yellow, in: .rect(cornerRadius: 4))
        }
    }

    #if os(iOS)
    private static func sky(_ background: String) -> String {
        """
        <SubscriptionStoreView groupID="21439203" style="subscriptionStoreControlBackground(\(background))">
            <VStack style="containerBackground(for: .subscriptionStoreFullHeight, content: :sky)"><Text>Sky</Text><Color template="sky" name="blue"/></VStack>
            <Text style="font(.largeTitle).opacity(0.3)">More</Text>
        </SubscriptionStoreView>
        """
    }

    private var sky: some View {
        SubscriptionStoreView(groupID: "21439203") {
            VStack { Text("Sky") }.containerBackground(for: .subscriptionStoreFullHeight) { Color.blue }
            Text("More").font(.largeTitle).opacity(0.3)
        }
    }

    @Test("What is behind the choices and behind the whole store looks as in Swift")
    func backgrounds() async throws {
        _ = try await TestStore.open()
        try await expectMatch(Self.sky(".yellow"), registry: StorePage.registry(), size: StorePage.size, patience: Self.patience) {
            sky.subscriptionStoreControlBackground(.yellow)
        }
        try await expectMatch(Self.sky(".gradientMaterial"), registry: StorePage.registry(), size: StorePage.size, patience: Self.patience) {
            sky.subscriptionStoreControlBackground(.gradientMaterial)
        }
    }
    #endif

    @Test("An offer looks as in Swift")
    func offer() async throws {
        _ = try await TestStore.open()
        try await expectMatch(
            "<SubscriptionOfferView id='monthly' style='subscriptionOfferViewStyle(.compact)'><Image systemName='star'/></SubscriptionOfferView>",
            registry: StorePage.registry(), size: StorePage.size, patience: Self.patience
        ) {
            SubscriptionOfferView(id: "monthly") { Image(systemName: "star") }.subscriptionOfferViewStyle(.compact)
        }
    }
    #endif

    @Test("A subscription ends in the same way", arguments: ["<SubscriptionStoreView groupID='21439203'/>", "<SubscriptionStoreView productIDs='yearly,monthly'/>"])
    func subscription(element: String) async throws {
        _ = try await TestStore.open()
        let record = Record()
        let session = try await StorePage(
            "<VStack style='onInAppPurchaseCompletion(perform: ended)'>\(element)</VStack>", StorePage.registry { record.add(Self.words($0, $1)) }, record
        ).session
        await buy("monthly", in: FyreView(session: session), until: { record.all.count == 2 })
        #expect(record.all == ["app monthly success monthly", "page ended productID=monthly result=success"])
        await session.engine.shutdown()
    }

    @Test("A list has a limit, and an element that does not say what it sells is missing. The author reads both", arguments: [
        "<StoreView ids='LIST'/>", "<SubscriptionStoreView productIDs='LIST'/>", "<StoreView/>", "<ProductView id=''/>", "<SubscriptionStoreView/>",
        "<StoreView ids=' , '/>", "<StoreView ids='[coins]'/>",
    ])
    func refusals(element: String) async throws {
        _ = try await TestStore.open()
        let list = (0...MaxProducts.inStore).map { "p\($0)" }.joined(separator: ",")
        let messages = try await StorePage.messages(of: "<VStack>\(element.replacing("LIST", with: list))</VStack>")
        #expect(messages.count == 1, "\(messages)")
    }

    /// Each has run in a process with limits of its own before it came here.
    @Test("No page can end the app with what it wants to sell", arguments: [
        "<ProductView id='nope'/>", "<ProductView id='monthly'/>", "<StoreView ids='nope'/>", "<StoreView ids='coins,coins,nope'/>",
        "<SubscriptionStoreView groupID='nope'/>", "<SubscriptionStoreView groupID='21439203' visibleRelationships='upgrade'/>",
        "<SubscriptionStoreView productIDs='coins'/>", "<SubscriptionStoreView productIDs='coins,monthly,monthly,puzzles'/>",
        "<SubscriptionStoreView groupID='21439203' style='frame(width: 100000, height: 100000)'/>",
        "<SubscriptionStoreView groupID='21439203'><SubscriptionStoreView groupID='21439204'/></SubscriptionStoreView>",
    ])
    func survives(element: String) async throws {
        _ = try await TestStore.open()
        let session = try await StorePage("<VStack>\(element)</VStack>", StorePage.registry()).session
        let window = HostedWindow(FyreView(session: session), size: StorePage.size)
        #expect(await waitUntil { window.hasAppeared })
        // StoreKit has asked for the products of the view by then, and shows them.
        _ = try await Product.products(for: ["coins", "monthly", "puzzles"])
        window.layout()
        window.close()
        await session.engine.shutdown()
    }

    /// What a page does while the dialog of the App Store is open.
    enum Change: CaseIterable { case otherProduct, noProduct, noListener }

    @Test("The page also hears how a purchase ended if it has changed meanwhile, or if the product is gone", arguments: Change.allCases, Ending.allCases)
    func changedPage(change: Change, ending: Ending) async throws {
        let store = try await TestStore.open()
        try await ending.prepare(store)
        let record = Record()
        let page = try await StorePage("""
        <VStack><VStack style="onInAppPurchaseCompletion(perform: ended)"><ProductView id="coins"/></VStack><Text>Shop</Text></VStack>
        """, StorePage.registry { record.add(Self.words($0, $1)) })
        let (host, session) = (page.host, page.session)
        host.onInput { _, _, event in
            if case .customEvent(let node, let name, let detail, _) = event { record.add("\(name) at \(node)", detail) }
        }
        let product = try page.element("ProductView"), listener = try #require(product.parent), around = try #require(listener.parent)
        // StoreKit waits for the options, as the user would let it wait.
        let waits = Mutex(true)
        let view = FyreView(session: session).inAppPurchaseOptions { _ in
            _ = await waitUntil { !waits.withLock(\.self) }
            return []
        }
        await buy("coins", in: view, until: { record.all.contains { $0.hasPrefix("page") } }, leave: {
            switch change {
            case .otherProduct: host.emitOps(tabID: session.id, ops: [.setAttribute(nodeID: product.id, name: "id", value: "everything")])
            case .noProduct: host.emitOps(tabID: session.id, ops: [.removeNode(nodeID: product.id)])
            case .noListener: host.emitOps(tabID: session.id, ops: [.removeNode(nodeID: listener.id)])
            }
            let isChanged = await waitUntil {
                switch change {
                case .otherProduct: product.attributeValue(for: "id") == "everything"
                case .noProduct: session.store.node(for: product.id) == nil
                case .noListener: session.store.node(for: listener.id) == nil
                }
            }
            #expect(isChanged)
            waits.withLock { $0 = false }
        })
        session.dispatchCustomEvent(around.id, name: "last")
        #expect(await waitUntil { record.all.contains { $0.hasPrefix("page last") } })
        let ends = record.all.filter { $0.hasPrefix("page ended") }
        #expect(ends == ["page ended at \((change == .noListener ? around : listener).id) productID=coins result=\(ending.result)"])
        #expect(record.all.filter { $0.hasPrefix("app") }.count == 1)
        await page.close()
    }

    @Test("Of two elements around a product, only the inner one hears of a purchase, and what the app has around the page still gets its options")
    func innerAndOuter() async throws {
        _ = try await TestStore.open()
        let record = Record()
        let session = try await StorePage(
            """
            <VStack style="onInAppPurchaseCompletion(perform: outer)">
                <VStack style="onInAppPurchaseCompletion(perform: inner)"><ProductView id="coins"/></VStack>
            </VStack>
            """, StorePage.registry { record.add(Self.words($0, $1)) }, record
        ).session
        let view = FyreView(session: session).inAppPurchaseOptions { product in
            record.add("options \(product.id)")
            return []
        }
        await buy("coins", in: view, until: { record.all.contains { $0.hasPrefix("page") } })
        session.dispatchCustomEvent(try #require(session.store.root).id, name: "last")
        #expect(await waitUntil { record.all.contains { $0.hasPrefix("page last") } })
        #expect(record.all.dropLast() == ["options coins", "app coins success coins", "page inner productID=coins result=success"])
        await session.engine.shutdown()
    }

    /// The documentation says that only the inner action gets a purchase. With 27.3, both do.
    @Test("An action that the app has around the page gets what it gets around a view in Swift")
    func aroundThePage() async throws {
        let store = try await TestStore.open()
        let stock = Record()
        await buy("coins", in: ProductView(id: "coins").onInAppPurchaseCompletion { product, _ in stock.add("inner \(product.id)") }
            .onInAppPurchaseCompletion { product, _ in stock.add("outer \(product.id)") }, until: { !store.allTransactions().isEmpty && !stock.all.isEmpty })
        store.clearTransactions()
        let record = Record()
        let session = try await StorePage(
            "<ProductView id='coins' style='onInAppPurchaseCompletion(perform: ended)'/>", StorePage.registry { product, _ in record.add("inner \(product.id)") }, record
        ).session
        let view = FyreView(session: session).onInAppPurchaseCompletion { product, _ in record.add("outer \(product.id)") }
        await buy("coins", in: view, until: { record.all.contains { $0.hasPrefix("page") } && record.all.count > stock.all.count })
        #expect(record.all.filter { !$0.hasPrefix("page") } == stock.all)
        #expect(record.all.filter { $0.hasPrefix("page") } == ["page ended productID=coins result=success"])
        await session.engine.shutdown()
    }

    @Test("In a view that opens in a stack, the modifiers from around the stack count, too")
    func openedView() async throws {
        _ = try await TestStore.open()
        let record = Record()
        let session = try await StorePage(
            """
            <NavigationStack style="onInAppPurchaseCompletion(perform: ended)">
                <VStack open="true" style="navigationDestination(isPresented: attr(open), destination: :shop)">
                    <Text>Welcome</Text><ProductView template="shop" id="coins"/>
                </VStack>
            </NavigationStack>
            """, StorePage.registry { record.add(Self.words($0, $1)) }, record
        ).session
        let buttons = Buttons()
        let window = HostedWindow(FyreView(session: session).productViewStyle(ProductButtons(buttons: buttons)), size: StorePage.size)
        #expect(await waitUntil { buttons.buy["coins"] != nil })
        buttons.buy["coins"]?()
        #expect(await waitUntil { record.all.contains("page ended productID=coins result=success") }, "\(record.all)")
        window.close()
        await session.engine.shutdown()
    }

    /// `onInAppPurchaseCompletion` of the page is not there, so StoreKit does what it does by itself.
    @Test("Without a function of the app, a purchase takes the way that it takes in Swift, and the page hears nothing")
    func withoutHandler() async throws {
        let store = try await TestStore.open()
        func unfinished(after view: some View) async -> [String] {
            store.clearTransactions()
            await buy("coins", in: view, until: { !store.allTransactions().isEmpty })
            return await Self.unfinished()
        }
        let expected = await unfinished(after: ProductView(id: "coins"))
        #expect(expected == ["coins"])
        let record = Record()
        let session = try await StorePage(
            "<ProductView id='coins' style='onInAppPurchaseStart(perform: started); onInAppPurchaseCompletion(perform: ended)'/>", StorePage.registry(), record
        ).session
        #expect(await unfinished(after: FyreView(session: session)) == expected)
        session.dispatchCustomEvent(try #require(session.store.root).id, name: "last")
        #expect(await waitUntil { !record.all.isEmpty })
        #expect(record.all == ["page last"])
        await session.engine.shutdown()
    }

    @Test("Nobody can buy anything on a screen of the app, because the page is not there")
    func screenOfTheApp() async throws {
        struct EnabledStyle: ProductViewStyle {
            struct Reader: View {
                let record: Record
                @Environment(\.isEnabled) private var isEnabled

                var body: some View { Text("Coins").onAppear { record.add(isEnabled ? "enabled" : "disabled") } }
            }
            let record: Record

            func makeBody(configuration: Configuration) -> some View { Reader(record: record) }
        }
        func enabled(in view: some View) async -> Set<String> {
            let record = Record()
            let window = HostedWindow(view.productViewStyle(EnabledStyle(record: record)), size: StorePage.size)
            #expect(await waitUntil { !record.all.isEmpty })
            window.close()
            return Set(record.all)
        }
        _ = try await TestStore.open()
        let host = LocalVMLMockHost()
        host.registerDynamicRoute("/later") { _ in .later }
        let engine = FyreEngine(host: host, registry: StorePage.registry { _, _ in }, bundledTemplates: "<ProductView template='connecting' id='coins'/>")
        let screen = FyreView(url: URL(string: "https://fyre.local/later"), engine: engine, loadingIndicatorDelay: .zero)
        #expect(await enabled(in: screen) == ["disabled"])
        await engine.shutdown()

        let page = try await StorePage("<ProductView id='coins'/>")
        #expect(await enabled(in: FyreView(session: page.session)) == ["enabled"])
        await page.close()
    }
}
#endif
