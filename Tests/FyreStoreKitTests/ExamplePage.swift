#if os(iOS) || os(macOS)
import Foundation
import Testing

/// A page of the example app. The README shows it next to its pictures.
struct ExamplePage: CustomTestStringConvertible, Sendable {
    /// The folder of this package. A simulator can read it, too.
    static let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    let name: String
    let text: String

    var testDescription: String { name }

    static let all: [ExamplePage] = {
        let folder = package.appending(path: "Example/Sources/ExamplePages/Pages")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "vml" }.sorted { $0.path < $1.path }.compactMap { file in
            (try? String(contentsOf: file, encoding: .utf8)).map { ExamplePage(name: file.deletingPathExtension().lastPathComponent, text: $0) }
        }
    }()
}
#endif
