import FyreBridge
import FyreSwiftUI
import StoreKit
import SwiftUI

/// What the app does with a purchase in one of its pages, with the arguments of `onInAppPurchaseCompletion` in StoreKit.
typealias PurchaseHandler = @MainActor (Product, Result<Product.PurchaseResult, any Error>) async -> Void

extension FyreElementRegistry {
    /// Lets the pages of your app sell something, with the views of StoreKit.
    ///
    /// ```swift
    /// let registry = FyreElementRegistry.standard()
    /// registry.registerStoreViews { product, result in
    ///     guard case .success(.success(.verified(let transaction))) = result else { return }
    ///     library.unlock(product.id)
    ///     await transaction.finish()
    /// }
    /// ```
    ///
    /// A page then has `<ProductView>`, `<StoreView>`, `<SubscriptionStoreView>` and `<SubscriptionOfferView>`, and their modifiers:
    ///
    /// ```vml
    /// <ProductView id="coins" style="productViewStyle(.compact)" />
    /// ```
    ///
    /// StoreKit gives each purchase to `onInAppPurchaseCompletion`, and never to a page. There, your app checks the transaction, unlocks what the user has
    /// bought, and calls `finish()`. The page hears how the purchase ended as soon as the function returns.
    ///
    /// Some purchases end while no page is there, for example when a parent agrees later. So your app also has to go through `Transaction.updates` from its
    /// start, as every app that sells something.
    ///
    /// Without the function, StoreKit does what it does by itself, and a page hears nothing of its purchases. StoreKit then keeps the transaction in
    /// `Transaction.unfinished`.
    public func registerStoreViews(
        onInAppPurchaseCompletion handler: (@MainActor (Product, Result<Product.PurchaseResult, any Error>) async -> Void)? = nil
    ) {
        registerStoreElement("ProductView", handler) { ProductElement(node: $0) }
        registerStoreElement("StoreView", handler) { StoreElement(node: $0) }
        registerStoreElement("SubscriptionStoreView", handler) { SubscriptionStoreElement(node: $0) }
        #if os(iOS) || os(visionOS)
        registerStoreElement("SubscriptionOfferView", handler) { SubscriptionOfferElement(node: $0) }
        registerSubscriptionOfferModifiers()
        #endif
        registerProductModifiers()
        registerSubscriptionModifiers()
        registerPurchaseModifiers(appHandles: handler != nil)
    }

    private func registerStoreElement<Element: View>(
        _ name: String, _ handler: PurchaseHandler?, _ make: @escaping @MainActor @Sendable (FyreNode) -> Element
    ) {
        registerView(name) { node in OnSale(element: make(node), handler: handler) }
    }
}

/// An element that sells something. StoreKit talks to the App Store by itself, so nobody can buy anything on an offline, loading or error screen.
private struct OnSale<Element: View>: View {
    let element: Element
    let handler: PurchaseHandler?
    @Environment(\.fyreContext) private var page

    var body: some View { element.disabled(page.isLifecycleScreen).modifier(PurchaseCompletion(handler: handler)) }
}

// MARK: - Products

/// `<ProductView>` with the arguments of `ProductView(id:prefersPromotionalIcon:icon:placeholderIcon:)`. Its children are the icon.
private struct ProductElement: View {
    let node: FyreNode
    @Environment(\.fyreContext) private var page

    var body: some View {
        let isPromotional = node.presenceBool(for: "prefersPromotionalIcon", session: page.session)
        if let id = page.productID("id", of: node) {
            if node.hasTemplate("placeholderIcon") {
                ProductView(id: id, prefersPromotionalIcon: isPromotional) { node.childrenViews() } placeholderIcon: {
                    node.childrenViews(in: "placeholderIcon")
                }
            } else if node.hasViews {
                ProductView(id: id, prefersPromotionalIcon: isPromotional) { node.childrenViews() }
            } else {
                ProductView(id: id, prefersPromotionalIcon: isPromotional)
            }
        }
    }
}

/// `<StoreView>` with the arguments of `StoreView(ids:prefersPromotionalIcon:icon:placeholderIcon:)`. Its children are the icon of each product.
private struct StoreElement: View {
    let node: FyreNode
    @Environment(\.fyreContext) private var page

    var body: some View {
        let isPromotional = node.presenceBool(for: "prefersPromotionalIcon", session: page.session)
        if let ids = page.productIDs("ids", of: node, atMost: MaxProducts.inStore) {
            if node.hasTemplate("placeholderIcon") {
                StoreView(ids: ids, prefersPromotionalIcon: isPromotional) { _ in node.childrenViews() } placeholderIcon: {
                    node.childrenViews(in: "placeholderIcon")
                }
            } else if node.hasViews {
                StoreView(ids: ids, prefersPromotionalIcon: isPromotional) { _ in node.childrenViews() }
            } else {
                StoreView(ids: ids, prefersPromotionalIcon: isPromotional)
            }
        }
    }
}

// MARK: - Subscriptions

/// `<SubscriptionStoreView>` with a `groupID` or `productIDs`. Its children stand above the choices.
private struct SubscriptionStoreElement: View {
    let node: FyreNode
    @Environment(\.fyreContext) private var page

    var body: some View {
        if node.attributeValue(for: "productIDs") != nil {
            if let ids = page.productIDs("productIDs", of: node, atMost: MaxProducts.inSubscriptionStore) {
                if node.hasViews {
                    SubscriptionStoreView(productIDs: ids) { content }
                } else {
                    SubscriptionStoreView(productIDs: ids)
                }
            }
        } else if let group = page.productID("groupID", of: node) {
            let relationships = node.relationships(in: "visibleRelationships", session: page.session) ?? .all
            if node.hasViews {
                SubscriptionStoreView(groupID: group, visibleRelationships: relationships) { content }
            } else {
                SubscriptionStoreView(groupID: group, visibleRelationships: relationships)
            }
        }
    }

    /// Every element of a page has a `zIndex`. StoreKit would see that of its content, and put a `containerBackground` in there in front of what is behind
    /// the choices. So each view gets a container that keeps it inside. One for all of them would not do: StoreKit looks at the views one by one.
    private var content: some View {
        Group(subviews: node.childrenViews()) { views in
            ForEach(views) { view in ZStack { view } }
        }
    }
}

#if os(iOS) || os(visionOS)
/// `<SubscriptionOfferView>` with an `id`, or with a `groupID` and its `visibleRelationship`. Its children are the icon.
private struct SubscriptionOfferElement: View {
    let node: FyreNode
    @Environment(\.fyreContext) private var page

    var body: some View {
        if node.attributeValue(for: "groupID") != nil {
            if let group = page.productID("groupID", of: node) { offer(in: group) }
        } else if let id = page.productID("id", of: node) {
            let isPromotional = node.presenceBool(for: "prefersPromotionalIcon", session: page.session)
            if node.hasTemplate("placeholderIcon") {
                SubscriptionOfferView(id: id, prefersPromotionalIcon: isPromotional) { node.childrenViews() } placeholderIcon: {
                    node.childrenViews(in: "placeholderIcon")
                }
            } else if node.hasViews {
                SubscriptionOfferView(id: id, prefersPromotionalIcon: isPromotional) { node.childrenViews() }
            } else {
                SubscriptionOfferView(id: id, prefersPromotionalIcon: isPromotional)
            }
        }
    }

    @ViewBuilder
    private func offer(in group: String) -> some View {
        if let relationship = node.relationships(in: "visibleRelationship", session: page.session) {
            if node.hasTemplate("placeholderIcon") {
                SubscriptionOfferView(groupID: group, visibleRelationship: relationship) { node.childrenViews() } placeholderIcon: {
                    node.childrenViews(in: "placeholderIcon")
                }
            } else if node.hasViews {
                SubscriptionOfferView(groupID: group, visibleRelationship: relationship) { node.childrenViews() }
            } else if node.attributeValue(for: "useAppIcon") != nil {
                let usesAppIcon = node.presenceBool(for: "useAppIcon", session: page.session)
                SubscriptionOfferView(groupID: group, visibleRelationship: relationship, useAppIcon: usesAppIcon)
            } else {
                SubscriptionOfferView(groupID: group, visibleRelationship: relationship)
            }
        } else if node.isBlank("visibleRelationship") {
            let _ = page.report("<SubscriptionOfferView> is left out: with a 'groupID', it needs a 'visibleRelationship', such as \"upgrade\".")
        }
    }
}
#endif

// MARK: - What a Page Names

/// How many products a list can have. StoreKit builds the choices of a `<SubscriptionStoreView>` all at once, and each took 8 ms of the main thread in a
/// simulator. A `<StoreView>` only builds the rows on the screen, but StoreKit looks at the whole list several times: 1000 products took a quarter of a
/// second, and 10,000 took 20.
enum MaxProducts {
    static let inStore = 400
    static let inSubscriptionStore = 20
}

extension FyreRenderContext {
    /// The name of a product or a group in an attribute.
    @MainActor
    fileprivate func productID(_ name: String, of node: FyreNode) -> String? {
        if let id = node.attributeValue(for: name), !node.isBlank(name) { return id }
        report("<\(node.tagName)> is left out: '\(name)' has to name what it sells.")
        return nil
    }

    /// The products in a list.
    @MainActor
    fileprivate func productIDs(_ name: String, of node: FyreNode, atMost limit: Int) -> [String]? {
        guard productID(name, of: node) != nil, let ids = node.products(in: name, session: session) else { return nil }
        guard ids.count > limit else { return ids }
        report("<\(node.tagName)> names \(ids.count) products, and shows the first \(limit).", hint: "Use several views, or several pages.")
        return Array(ids.prefix(limit))
    }
}

extension FyreNode {
    /// `coins,everything`
    func products(in name: String, session: FyreTabSession?) -> [String]? {
        words(in: name, expected: "products with commas in between, such as \"coins,everything\"", session: session) { $0 }
    }

    /// `upgrade`, or `current,upgrade`
    func relationships(in name: String, session: FyreTabSession?) -> Product.SubscriptionRelationship? {
        let expected = "\"all\", \"current\", \"upgrade\", \"downgrade\" or \"crossgrade\", or several with commas in between, such as \"current,upgrade\""
        let relationships: [Product.SubscriptionRelationship]? = words(in: name, expected: expected, session: session) {
            switch $0 {
            case "all": .all
            case "current": .current
            case "upgrade": .upgrade
            case "downgrade": .downgrade
            case "crossgrade": .crossgrade
            default: nil
            }
        }
        return relationships.map { $0.reduce([]) { $0.union($1) } }
    }

    /// The words of a list with commas in between. If there is none, or if one of them is wrong, the author of the page reads what is expected.
    private func words<Word>(in name: String, expected: String, session: FyreTabSession?, parse: (String) -> Word?) -> [Word]? {
        attributeValue(for: name, expected: expected, session: session) { text in
            // A list as in Swift would otherwise name products that nobody has.
            guard !text.contains(where: "[]()'\"".contains) else { return nil }
            let texts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let words = texts.compactMap(parse)
            return words.isEmpty || words.count < texts.count ? nil : words
        }
    }

    /// Whether an attribute is missing or says nothing.
    fileprivate func isBlank(_ name: String) -> Bool { (attributeValue(for: name) ?? "").allSatisfy(\.isWhitespace) }

    /// Whether the element has something to show, and not only templates and the white space between them.
    fileprivate var hasViews: Bool {
        nonTemplateChildren().contains { $0.kind == .element || $0.kind == .text && !$0.textValue.allSatisfy(\.isWhitespace) }
    }
}
