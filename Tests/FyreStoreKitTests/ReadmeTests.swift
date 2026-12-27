#if os(iOS) || os(macOS)
import Foundation
import SwiftUI
import Testing
import FyreSwiftUI
import FyreTestSupport
import FyreStoreKit

/// Whoever copies a page out of the README gets a shop, and no message on the console.
@MainActor
@Suite("README", .oneAtATime)
struct ReadmeTests {
    private nonisolated static let text = (try? String(contentsOf: ExamplePage.package.appending(path: "README.md"), encoding: .utf8)) ?? ""
    private nonisolated static let pages = text.matches(of: /```vml\n(.*?)```/.dotMatchesNewlines()).map { String($0.1) }

    @Test("The README has pages")
    func count() { #expect(Self.pages.count > 2) }

    @Test("The README shows the pages of its pictures as they are", arguments: ExamplePage.all)
    func example(page: ExamplePage) { #expect(Self.pages.contains(page.text)) }

    @Test("The Swift code of the README is compiled")
    func code() throws {
        func lines(_ text: String) -> String {
            text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("import ") }.joined(separator: "\n")
        }
        let samples = lines(try String(contentsOf: ExamplePage.package.appending(path: "Tests/FyreStoreKitTests/SampleTests.swift"), encoding: .utf8))
        let codes = Self.text.matches(of: /```swift\n(.*?)```/.dotMatchesNewlines()).map { lines(String($0.1)) }
        #expect(codes.count > 1)
        for code in codes { #expect(samples.contains(code), "\(code)") }
    }

    @Test("Every picture of the README is there")
    func pictures() {
        let pictures = Set(Self.text.matches(of: /docs\/images\/[\w-]+\.\w+/).map { String($0.0) })
        #expect(!pictures.isEmpty)
        for picture in pictures { #expect(FileManager.default.fileExists(atPath: ExamplePage.package.appending(path: picture).path), "\(picture)") }
    }

    /// Without the test store, StoreKit would ask the App Store as soon as one of its views is on the screen. So only their children are there.
    @Test("No page in the README has a mistake in its styles", arguments: pages)
    func styles(page: String) async throws {
        let registry = StorePage.registry { _, _ in }
        for name in ["ProductView", "StoreView", "SubscriptionStoreView", "SubscriptionOfferView"] { registry.registerView(name) { $0.childrenViews() } }
        #expect(try await StorePage.messages(of: page, registry) == [])
    }

    #if targetEnvironment(simulator)
    @Test("No page in the README has a mistake", .enabled(if: TestStore.isThere), arguments: pages)
    func pages(page: String) async throws {
        _ = try await TestStore.open()
        #expect(try await StorePage.messages(of: page) == [])
    }
    #endif
}
#endif
