#if targetEnvironment(simulator) && !os(watchOS)
import Foundation
import SwiftUI
import Testing
import UIKit
import FyreSwiftUI
import FyreTestSupport

/// Shows the pages of the README, one after the other, while `./scripts/screenshots.sh` takes their pictures. Only a test has the test store: an app that
/// somebody starts outside of Xcode would ask the App Store.
@MainActor
@Suite("Pictures", .oneAtATime, .enabled(if: TestStore.isThere && ProcessInfo.processInfo.environment["FYRE_PICTURES"] != nil))
struct PictureTests {
    private let environment = ProcessInfo.processInfo.environment

    /// `FYRE_PICTURES` is a folder. As soon as a page is there, the test puts a file with its name into it, and goes on when the script has removed that.
    @Test("The pages of the README on the whole screen")
    func pictures() async throws {
        _ = try await TestStore.open()
        // Only a debug build shows warnings on the screen, for the author of the page. StoreKit has no background for an Apple Vision Pro, for example.
        let severity = FyreDiagnostics.minimumSeverity
        FyreDiagnostics.minimumSeverity = .error
        defer { FyreDiagnostics.minimumSeverity = severity }
        let folder = URL(filePath: try #require(environment["FYRE_PICTURES"]))
        for name in try #require(environment["FYRE_PAGES"]).split(separator: " ") {
            let text = try String(contentsOf: folder.appending(path: "\(name).vml"), encoding: .utf8)
            for look in try #require(environment["FYRE_LOOKS"]).split(separator: " ") {
                let page = try await StorePage(text, StorePage.registry { _, _ in })
                let screen = sceneOfApp.effectiveGeometry.coordinateSpace.bounds.size
                let window = HostedWindow(FyreView(session: page.session), size: screen, colorScheme: look == "dark" ? .dark : .light)
                #expect(await settledDrawing(patience: .seconds(3)) { window.draw() } != nil)
                let sign = folder.appending(path: look == "dark" ? "\(name)-dark.ready" : "\(name).ready")
                try Data().write(to: sign)
                #expect(await waitUntil(timeout: .seconds(60)) { !FileManager.default.fileExists(atPath: sign.path) })
                window.close()
                await page.close()
            }
        }
    }
}
#endif
