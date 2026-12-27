import FyreBridge
import FyreSwiftUI
import StoreKit
import SwiftUI

// The modifier of a page is not the `onInAppPurchaseCompletion` of StoreKit. Apple's documentation says that only the innermost one gets a purchase, and
// then `Transaction.updates` never has it. So a page would take the transaction away from the app. It only notes which event the page wants. The views of
// this package have the modifier of StoreKit, and it goes to the app first.

extension FyreElementRegistry {
    func registerPurchaseModifiers(appHandles: Bool) {
        registerViewModifier("onInAppPurchaseStart", isInherited: true) { PurchaseStart(event: try $0.value("perform"), appHandles: appHandles) }
        registerViewModifier("onInAppPurchaseCompletion", isInherited: true) { PurchaseReporting(event: try $0.value("perform"), appHandles: appHandles) }
    }
}

/// Gives each purchase to the app, and then tells the page.
struct PurchaseCompletion: ViewModifier {
    let handler: PurchaseHandler?
    @Environment(\.purchaseReport) private var report

    func body(content: Content) -> some View {
        if let handler {
            content.onInAppPurchaseCompletion { product, result in
                await handler(product, result)
                report?.send(product, result)
            }
        } else {
            content
        }
    }
}

/// `onInAppPurchaseStart(perform: started)` tells the page that the user wants to buy something.
private struct PurchaseStart: ViewModifier {
    let event: FyreEventName
    let appHandles: Bool
    @Environment(\.fyreContext) private var page

    func body(content: Content) -> some View {
        if appHandles {
            content.onInAppPurchaseStart { page.send(event, ["productID": $0.id], isFromUser: true) }
        } else {
            // The page would wait for an end that it never hears of.
            let _ = page.reportMissingHandler()
            content
        }
    }
}

/// `onInAppPurchaseCompletion(perform: bought)`
private struct PurchaseReporting: ViewModifier {
    let event: FyreEventName
    let appHandles: Bool
    @Environment(\.fyreContext) private var page

    func body(content: Content) -> some View {
        if appHandles {
            content.environment(\.purchaseReport, PurchaseReport(event: event, page: page))
        } else {
            let _ = page.reportMissingHandler()
            content
        }
    }
}

extension FyreRenderContext {
    /// Sends the event that the page has named in a modifier, such as `bought` in `onInAppPurchaseCompletion(perform: bought)`.
    @MainActor
    func send(_ event: FyreEventName, _ detail: [String: String] = [:], isFromUser: Bool = false) {
        guard let node else { return }
        dispatchCustomEvent(node.id, name: event.rawValue, detail: detail, isFromUser: isFromUser)
    }

    /// The author reads it once for each element, also if it has both modifiers.
    @MainActor
    fileprivate func reportMissingHandler() {
        report(
            "The page does not hear of purchases, because the app does not say what it does with them.",
            hint: "In the app, give `onInAppPurchaseCompletion` to `registerStoreViews`. It gets each purchase before the page hears of it."
        )
    }
}

/// How a page hears of a purchase. It never gets a transaction, a receipt or anything else that could look like a proof.
@MainActor
struct PurchaseReport {
    private struct Element { weak var node: FyreNode? }

    private let event: FyreEventName
    private let page: FyreRenderContext
    /// The element with the modifier, and those around it.
    private let elements: [Element]

    init(event: FyreEventName, page: FyreRenderContext) {
        (self.event, self.page) = (event, page)
        elements = page.node.map { sequence(first: $0, next: \.parent).map { Element(node: $0) } } ?? []
    }

    /// The dialog of the App Store can stay open for minutes, and the page can change meanwhile. If it has removed the element with the modifier, the closest
    /// one around it that is still there gets the event. It would have come there, too, because events bubble. If the whole page is gone, nobody hears of it.
    func send(_ product: Product, _ result: Result<Product.PurchaseResult, any Error>) {
        if case .success(.success(.unverified(_, let error))) = result {
            page.report(
                "StoreKit does not trust the signature of a purchase, so the page hears `failure`: \(error.localizedDescription)",
                hint: "Do not unlock anything for it in `onInAppPurchaseCompletion`."
            )
        }
        guard let session = page.session,
              let node = elements.lazy.compactMap(\.node).first(where: { session.store.node(for: $0.id) === $0 }) else { return }
        page.dispatchCustomEvent(node.id, name: event.rawValue, detail: Self.detail(of: product.id, result))
    }

    /// The names are those of `Product.PurchaseResult`, and `failure` is that of `Result`.
    static func detail(of product: String, _ result: Result<Product.PurchaseResult, any Error>) -> [String: String] {
        let name = switch result {
        case .success(.success(.verified)): "success"
        case .success(.userCancelled): "userCancelled"
        case .success(.pending): "pending"
        // Also a purchase whose signature is wrong, and what a later version of StoreKit adds. The app has got it, and decides.
        default: "failure"
        }
        return ["productID": product, "result": name]
    }
}

extension EnvironmentValues {
    /// The innermost `onInAppPurchaseCompletion` of the page.
    @Entry fileprivate var purchaseReport: PurchaseReport?
}
