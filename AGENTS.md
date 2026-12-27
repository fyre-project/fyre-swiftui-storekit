# AGENTS.md

**Fyre SwiftUI StoreKit** is an add-on for [Fyre SwiftUI](https://github.com/fyre-project/fyre-swiftui), and does nothing without it. Its library `FyreStoreKit` gives the pages of Fyre SwiftUI the elements and modifiers with which StoreKit sells something.

**The rules of [fyre-swiftui](https://github.com/fyre-project/fyre-swiftui/blob/main/AGENTS.md) hold here, too**, for the code, the tests and the commits. [Write an Add-on Library](https://github.com/fyre-project/fyre-swiftui/blob/main/Sources/FyreSwiftUI/FyreSwiftUI.docc/WritingALibrary.md) says what such a library can use of the client. What follows only holds here.

- **It only uses what is public in fyre-swiftui, and never has a copy of its code.** If something is missing there, it goes into fyre-swiftui first.
- **An attribute is plain data, without any Swift.** Only a style has Swift syntax.
- **All names are those of StoreKit.** Invent none, neither elements nor attributes, modifiers or events. `NamesTests` compares them with the framework.
- **The app gets the purchase, never the page.** No event has a transaction, a receipt, signed data or anything else that could look like a proof.
- **After each start of a purchase, a page hears exactly one end,** whatever happens to the page meanwhile.
- **A page must never end the app, or let it stand still.** Try a bad value in a process with a limit for its time and its memory first.
- **No view of StoreKit ever appears without a test store.** It would ask the App Store at once, on the account of whoever runs the tests. So on a Mac, a test shows none at all, and in a simulator, it opens the `TestStore` first.
- **The pictures in the README are real ones**, and the page next to them is the one in `Example/Sources/ExamplePages/Pages`. Take them again when something looks different, and look at each before you commit it.

## Commands

```bash
swift test                                    # Run the tests on a Mac that need no store, with the newest commit of the client
FYRE_SWIFTUI=../fyre-swiftui swift test       # The same with a client on this computer
./scripts/test-simulators.sh                  # Run all tests in simulators, which have the test store
./scripts/screenshots.sh                      # Take the pictures of the README again, in simulators
./scripts/lint.sh                             # Check the code with SwiftLint. --fix repairs most of it
./scripts/xcode-project.sh                    # Make the Xcode project of the example app again, after a change in Example/project.yml
```
