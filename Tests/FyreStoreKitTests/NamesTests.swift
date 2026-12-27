#if os(macOS)
import Foundation
import Testing
import FyreStoreKit
import FyreSwiftUI
import FyreTestSupport

/// Compares what a page can use with what StoreKit has for SwiftUI.
@MainActor
@Suite("Names of StoreKit", .oneAtATime)
struct NamesTests {
    /// What StoreKit has for SwiftUI and a page has not.
    private static let leftOut: [String: Set<String>] = [
        "A Mac has none of these, only iPhone, iPad and Vision Pro": [
            "SubscriptionOfferView", "subscriptionOfferViewButtonVisibility", "subscriptionOfferViewDetailAction", "subscriptionOfferViewStyle",
        ],
        "It asks a function of the app about each product, or for a signature. An app writes it around its `FyreView`": [
            "inAppPurchaseOptions", "preferredSubscriptionOffer", "preferredSubscriptionPricingTerms", "subscriptionIntroductoryOffer",
            "subscriptionPromotionalOffer",
        ],
        "It hands out products or transactions, and a page gets none": [
            "currentEntitlementTask", "storeProductTask", "storeProductsTask", "subscriptionStatusTask",
        ],
        "It is no part of these views, but opens a sheet of the App Store": [
            "appStoreMerchandising", "appStoreOverlay", "manageSubscriptionsSheet", "multiSeatDataSharingConsentSheet", "multiSeatInvitationBehavior",
            "multiSeatInvitationSheet", "offerCodeRedemption", "refundRequestSheet",
        ],
        "A page builds no groups inside of a `<SubscriptionStoreView>`": [
            "SubscriptionBillingPlanTypeGroupSet", "SubscriptionOptionGroup", "SubscriptionOptionGroupSet", "SubscriptionOptionSection",
            "SubscriptionPeriodGroupSet", "SubscriptionPricingModelGroupSet", "TupleStoreContent", "subscriptionStoreOptionGroupStyle",
        ],
        "It is a part of a style that is written in Swift": ["SubscriptionStoreButton", "SubscriptionStorePicker", "SubscriptionStorePickerOption"],
        "StoreKit makes it itself": [
            "AutomaticProductPlaceholderIcon", "AutomaticSubscriptionOptionGroupLabel", "AutomaticSubscriptionStoreMarketingContent",
            "AutomaticSubscriptionStorePickerOptionLabel", "SubscriptionStoreContentView",
        ],
    ]

    /// The interface of StoreKit for SwiftUI on each system. Each has names that others do not have.
    private nonisolated static let interfaces: [String] = [
        ("macosx", "arm64e-apple-macos"), ("iphoneos", "arm64e-apple-ios"), ("appletvos", "arm64e-apple-tvos"), ("watchos", "arm64e-apple-watchos"),
        ("xros", "arm64e-apple-xros"),
    ].compactMap { sdk, target in
        let output = Pipe(), process = Process()
        process.executableURL = URL(filePath: "/usr/bin/xcrun")
        process.arguments = ["--sdk", sdk, "--show-sdk-path"]
        process.standardOutput = output
        process.standardError = Pipe()
        guard (try? process.run()) != nil, let path = try? output.fileHandleForReading.readToEnd() else { return nil }
        let folder = URL(filePath: String(decoding: path, as: UTF8.self).trimmingCharacters(in: .newlines))
        let module = "System/Library/Frameworks/_StoreKit_SwiftUI.framework/Modules/_StoreKit_SwiftUI.swiftmodule/\(target).swiftinterface"
        return try? String(contentsOf: folder.appending(path: module), encoding: .utf8)
    }

    /// After a new Xcode, this says what is new in StoreKit.
    @Test("A page has all names of StoreKit for SwiftUI, or the list says why not", .enabled(if: interfaces.count == 5))
    func names() throws {
        var names: Set<String> = []
        for interface in Self.interfaces {
            var type = ""
            for line in interface.split(separator: "\n") {
                if let start = line.firstMatch(of: /^(?:@\S+ )*(?:public )?(?:struct|enum|protocol|extension) (?:\w+::)?(\w+)/) { type = String(start.1) }
                if line == "}" { type = "" }
                // A view, or a part of one.
                let isPart = /^(?:@\S+ )*public struct (\w+)(?:<.*>)? : (?:\w+::)?(?:View|StoreContent)\b/
                if let part = line.firstMatch(of: isPart) { names.insert(String(part.1)) }
                if type == "View", let function = line.firstMatch(of: /\bpublic func (\w+)/), !function.1.hasPrefix("_") { names.insert(String(function.1)) }
            }
        }
        #expect(names.count > 45)
        let registry = FyreElementRegistry.standard()
        registry.registerStoreViews()
        let ours = registry.registeredElementNames.union(registry.registeredModifierNames), theirs = names.subtracting(ours)
        let known = Self.leftOut.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        #expect(theirs.subtracting(known).sorted() == [], "A page does not have these")
        #expect(known.subtracting(theirs).sorted() == [], "The list is out of date")

        // The other way round: nothing here is a name that StoreKit does not have.
        let standard = FyreElementRegistry.standard()
        let added = ours.subtracting(standard.registeredElementNames).subtracting(standard.registeredModifierNames)
        #expect(added.subtracting(names).sorted() == [])
    }
}
#endif
