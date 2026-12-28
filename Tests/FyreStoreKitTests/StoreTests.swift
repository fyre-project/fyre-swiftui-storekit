#if !os(watchOS)
import Foundation
import StoreKit
import SwiftUI
import Testing
import FyreCraneMock
@testable import FyreStoreKit
import FyreSwiftUI
import FyreTestSupport

/// What a page says about a purchase, without a view of StoreKit on the screen.
@MainActor
@Suite("Pages with purchases", .oneAtATime)
struct StoreTests {
    @Test("The page hears which product it was and what has happened, and nothing that could look like a proof")
    func report() {
        func detail(_ result: Result<Product.PurchaseResult, any Error>) -> [String: String] { PurchaseReport.detail(of: "coins", result) }
        #expect(detail(.success(.pending)) == ["productID": "coins", "result": "pending"])
        #expect(detail(.success(.userCancelled)) == ["productID": "coins", "result": "userCancelled"])
        #expect(detail(.failure(StoreKitError.unknown)) == ["productID": "coins", "result": "failure"])
    }

    @Test("If the app does not say what it does with a purchase, the author of the page reads that once, and what is missing")
    func forgottenHandler() async throws {
        let page = "<VStack style='onInAppPurchaseStart(perform: started); onInAppPurchaseCompletion(perform: bought)'><Text>Shop</Text></VStack>"
        let messages = try await StorePage.messages(of: page, StorePage.registry())
        #expect(messages.count == 1 && messages.allSatisfy { $0.contains("does not hear of purchases") }, "\(messages)")
        #expect(try await StorePage.messages(of: page) == [])
    }

    // MARK: - Attributes

    @Test("A list of products is plain text with commas", arguments: [
        ("coins,everything", ["coins", "everything"]), (" coins , com.example.all_2 ,", ["coins", "com.example.all_2"]), ("coins", ["coins"]),
    ])
    func productList(text: String, products: [String]) async throws {
        let page = try await StorePage("<StoreView ids='\(text)'/>")
        #expect(try page.element("StoreView").products(in: "ids", session: page.session) == products)
        await page.close()
    }

    @Test("A relationship is a plain word, and several have commas in between", arguments: [
        ("upgrade", "upgrade"), ("current,upgrade", "current upgrade"), ("downgrade, crossgrade", "downgrade crossgrade"),
        ("all", "current upgrade downgrade crossgrade"),
    ])
    func relationshipList(text: String, names: String) async throws {
        let page = try await StorePage("<SubscriptionStoreView visibleRelationships='\(text)'/>")
        let found = try #require(page.element("SubscriptionStoreView").relationships(in: "visibleRelationships", session: page.session))
        let all: [(name: String, relationship: Product.SubscriptionRelationship)] = [
            ("current", .current), ("upgrade", .upgrade), ("downgrade", .downgrade), ("crossgrade", .crossgrade),
        ]
        #expect(all.filter { found.contains($0.relationship) }.map(\.name).joined(separator: " ") == names)
        await page.close()
    }

    /// An attribute is data. Only a `style` has Swift code.
    @Test("Swift code in an attribute is a mistake, and the author reads how it is written", arguments: [
        ("ids", "[&quot;coins&quot;, &quot;everything&quot;]", "coins,everything"), ("ids", "[&apos;coins&apos;]", "coins,everything"),
        ("ids", "[coins]", "coins,everything"), ("ids", " , ", "coins,everything"), ("visibleRelationships", ".upgrade", "current,upgrade"),
        ("visibleRelationships", "[.current, .upgrade]", "current,upgrade"), ("visibleRelationships", "upgrades", "current,upgrade"),
        ("visibleRelationships", "current,upgrades", "current,upgrade"),
    ])
    func swiftCode(name: String, text: String, example: String) async throws {
        var messages: [String] = []
        let observer = FyreDiagnostics.addObserver { messages.append("\($0.code) \($0.message)") }
        defer { FyreDiagnostics.removeObserver(observer) }
        let page = try await StorePage("<StoreView \(name)='\(text)'/>")
        let store = try page.element("StoreView")
        if name == "ids" {
            #expect(store.products(in: name, session: page.session) == nil)
        } else {
            #expect(store.relationships(in: name, session: page.session) == nil)
        }
        #expect(await waitUntil { !messages.isEmpty })
        _ = await waitUntilStill { messages.count }
        #expect(messages.count == 1 && messages.allSatisfy { $0.hasPrefix("FYRE-ATTR-001") && $0.contains("\"\(example)\"") }, "\(messages)")
        await page.close()
    }

    // MARK: - Styles

    /// What a page can write, on every system that has it.
    private nonisolated static let styles: [String] = {
        var styles = [
            "productViewStyle(.automatic)", "productViewStyle(.regular)", "productDescription(.hidden)", "storeButton(.visible, for: .restorePurchases)",
            "storeButton(.hidden, for: .signIn, .policies, .restorePurchases)", "subscriptionStoreControlStyle(.buttons)",
            "subscriptionStoreControlStyle(.automatic, placement: .automatic)", "subscriptionStoreControlIcon(icon: :star)",
            "subscriptionStoreSignInAction(signIn)", "subscriptionStorePolicyDestination(for: .privacyPolicy, destination: :star)",
            "subscriptionStorePolicyForegroundStyle(.blue)", "subscriptionStorePolicyForegroundStyle(.blue, .gray)",
            "onInAppPurchaseStart(perform: started)", "onInAppPurchaseCompletion(perform: bought)",
        ]
        #if !os(visionOS)
        styles += ["productViewStyle(.compact)"]
        #endif
        #if !os(tvOS)
        styles += [
            "productViewStyle(.large)", "storeButton(.visible, for: .cancellation, .redeemCode)", "productIconBorder()",
            "subscriptionStoreControlStyle(.pagedPicker, placement: .bottomBar)", "subscriptionStoreControlStyle(.compactPicker)",
            "subscriptionStoreControlStyle(.pagedProminentPicker, placement: .buttonsInBottomBar)", "subscriptionStoreControlStyle(.picker, placement: .scrollView)",
            "subscriptionStoreButtonLabel(.price)", "subscriptionStoreButtonLabel(.multiline.displayName)", "subscriptionStoreButtonLabel(.singleLine.action)",
            "subscriptionStorePickerItemBackground(.yellow)", "subscriptionStorePickerItemBackground(.thinMaterial, in: .rect(cornerRadius: 4))",
        ]
        #endif
        #if os(iOS) || os(macOS)
        styles += [
            "subscriptionStoreControlStyle(.prominentPicker)", "subscriptionStoreControlBackground(.gradientMaterial)",
            "subscriptionStoreControlBackground(.blue.gradient)",
        ]
        #endif
        #if !os(visionOS)
        styles += [
            "containerBackground(.blue, for: .subscriptionStore)", "containerBackground(for: .subscriptionStoreHeader, content: :star)",
            "containerBackground(for: .subscriptionStoreFullHeight, alignment: .top, content: :star)",
        ]
        #endif
        #if os(iOS)
        // The client has this place.
        styles += ["containerBackground(.blue, for: .navigation)"]
        #endif
        #if os(iOS) || os(visionOS)
        styles += [
            "subscriptionOfferViewStyle(.compact)", "subscriptionOfferViewDetailAction(details)",
            "subscriptionOfferViewButtonVisibility(.hidden, for: .detailLink)",
        ]
        #endif
        return styles
    }()

    private static func page(_ style: String) -> String {
        "<VStack style=\"\(style)\"><Text>Shop</Text><Image template=\"star\" systemName=\"star\"/></VStack>"
    }

    @Test("A page writes the modifiers of StoreKit as in Swift", arguments: styles)
    func modifier(style: String) async throws { #expect(try await StorePage.messages(of: Self.page(style)) == []) }

    @Test("A modifier with something that StoreKit does not have is left out, and the author reads that", arguments: [
        "productViewStyle(.huge)", "storeButton(.visible)", "storeButton(.visible, for: .restorePurchases, .refund)", "subscriptionStoreControlStyle(.wheel)",
        "subscriptionStoreControlStyle(.buttons, placement: .middle)", "subscriptionStoreSignInAction()", "onInAppPurchaseCompletion(bought)",
        "subscriptionStorePolicyDestination(for: .privacyPolicy)", "subscriptionStorePolicyDestination(for: .cookies, destination: :star)",
        "containerBackground(.blue, for: .shop)",
    ])
    func wrongModifier(style: String) async throws {
        let messages = try await StorePage.messages(of: Self.page(style))
        #expect(messages.count == 1, "\(messages)")
    }

    #if !os(tvOS)
    /// On an iPhone, StoreKit opens Safari inside of the app for it, and Safari ends the app over any other address.
    @Test("The terms of a subscription are at the address of a website, which can be relative to the page, and at no other one", arguments: [
        ("https://example.com/terms", true), ("/terms", true), ("terms?lang=en", true), ("mailto:a@example.com", false), ("about:blank", false),
        ("file:///etc/hosts", false), ("tel:1", false), ("https://me:secret@example.com/", false), ("", false),
    ])
    func policyAddress(address: String, isAllowed: Bool) async throws {
        for (url, terms) in [("URL(string: '\(address)')", "#none"), ("attr(terms)", address)] {
            let style = "subscriptionStorePolicyDestination(url: \(url), for: .termsOfService)"
            let messages = try await StorePage.messages(of: "<Text terms=\"\(terms)\" style=\"\(style)\">A</Text>")
            #expect(messages.count == (isAllowed ? 0 : 1), "\(messages)")
        }
    }

    @Test("A text alone is no address, and the author reads what is", arguments: ["'/terms'", "'https://example.com/terms'", ":terms", "3"])
    func textAlone(url: String) async throws {
        let messages = try await StorePage.messages(of: Self.page("subscriptionStorePolicyDestination(url: \(url), for: .termsOfService)"))
        #expect(messages.count == 1, "\(messages)")
        #expect(messages.first?.contains(#"URL(string: "/terms")"#) == true && messages.first?.contains("attr(terms)") == true, "\(messages)")
    }
    #endif
}
#endif
