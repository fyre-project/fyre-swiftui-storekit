import FyreCraneMock
import FyreStoreKit
import FyreSwiftUI
import SwiftUI

/// Shows one of the pages in the folder `Pages`. The pictures in the README are from here.
///
/// Start it in Xcode: the scheme has a test store, and only that sells what the pages offer.
public struct ExampleView: View {
    @State private var engine: FyreEngine
    private let page: String

    /// `-page shop` in the arguments of the app opens `shop.vml`.
    public init() {
        let registry = FyreElementRegistry.standard()
        registry.registerStoreViews { _, result in
            guard case .success(.success(.verified(let transaction))) = result else { return }
            // Another app unlocks here what the user has bought.
            await transaction.finish()
        }
        let host = LocalVMLMockHost()
        for page in Bundle.module.urls(forResourcesWithExtension: "vml", subdirectory: "Pages") ?? [] {
            guard let text = try? String(contentsOf: page, encoding: .utf8) else { continue }
            host.registerRoute("/\(page.deletingPathExtension().lastPathComponent)", vml: text)
        }
        _engine = State(initialValue: FyreEngine(host: host, registry: registry))
        page = UserDefaults.standard.string(forKey: "page") ?? "magazine"
    }

    public var body: some View { FyreView(url: URL(string: "https://magazine.example/\(page)"), engine: engine) }
}
