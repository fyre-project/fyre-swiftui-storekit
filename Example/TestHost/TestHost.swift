import SwiftUI

/// The tests in the simulators run in this app, because StoreKit has a test store only for an app. It shows nothing itself: a view of StoreKit would ask the
/// App Store before the test store is there.
@main
struct TestHost: App {
    var body: some Scene {
        WindowGroup { Color.clear }
    }
}
