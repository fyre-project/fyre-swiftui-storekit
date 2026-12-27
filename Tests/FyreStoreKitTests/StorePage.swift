#if !os(watchOS)
import Foundation
import SwiftUI
import Synchronization
import Testing
import FyreBridge
import FyreCraneMock
@testable import FyreStoreKit
import FyreSwiftUI
import FyreTestSupport

/// What the page has heard, and what the app has got.
final class Record: Sendable {
    private let events = Mutex<[String]>([])
    var all: [String] { events.withLock(\.self) }
    func add(_ event: String) { events.withLock { $0.append(event) } }

    /// What the page has heard. The keys of its detail come in any order.
    func add(_ name: String, _ detail: String?) {
        let values = try? JSONDecoder().decode([String: String].self, from: Data((detail ?? "").utf8))
        add("page \(name)" + (values ?? [:]).sorted { $0.key < $1.key }.map { " \($0.key)=\($0.value)" }.joined())
    }
}

/// A page that can sell something, in a tab without a window.
///
/// The views of StoreKit ask the App Store as soon as they are on the screen. So they only appear in a simulator, with the test store of `Store.storekit`,
/// and never on a Mac or a device, where somebody has an account.
@MainActor
struct StorePage {
    static let size = CGSize(width: 390, height: 640)

    let host = LocalVMLMockHost()
    let session: FyreTabSession

    static func registry(_ handler: PurchaseHandler? = nil) -> FyreElementRegistry {
        let registry = FyreElementRegistry.standard()
        registry.registerStoreViews(onInAppPurchaseCompletion: handler)
        return registry
    }

    /// Opens a page, and notes in `record` what it hears.
    init(_ page: String, _ registry: FyreElementRegistry = registry(), _ record: Record = Record()) async throws {
        host.registerRoute("/page", vml: page)
        host.onInput { _, _, event in
            if case .customEvent(_, let name, let detail, _) = event { record.add(name, detail) }
        }
        session = try await FyreEngine(host: host, registry: registry).openTab(url: URL(string: "https://fyre.local/page"))
        let session = session
        #expect(await waitUntil { session.hasRenderedBody })
    }

    func close() async { await session.engine.shutdown() }

    /// The first element with this name.
    func element(_ name: String) throws -> FyreNode {
        func find(in node: FyreNode) -> FyreNode? { node.tagName == name ? node : node.children.lazy.compactMap(find).first }
        return try #require(session.store.root.flatMap(find), "There is no <\(name)>")
    }

    /// What the author of `page` reads while a window shows it, when nothing more comes.
    static func messages(of page: String, _ registry: FyreElementRegistry = registry { _, _ in }) async throws -> [String] {
        var messages: [String] = []
        let observer = FyreDiagnostics.addObserver { messages.append($0.message) }
        defer { FyreDiagnostics.removeObserver(observer) }
        let page = try await StorePage(page, registry)
        let window = HostedWindow(FyreView(session: page.session), size: size)
        #expect(await waitUntil { window.hasAppeared })
        _ = await waitUntilStill { messages.count }
        window.close()
        await page.close()
        return messages
    }
}
#endif
