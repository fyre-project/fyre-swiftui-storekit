<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/fyre-project/fyre-brand/main/svg/fyre-lockup-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/fyre-project/fyre-brand/main/svg/fyre-lockup-light.svg" />
    <img alt="fyre" src="https://raw.githubusercontent.com/fyre-project/fyre-brand/main/svg/fyre-lockup-dark.svg" height="64" />
  </picture>
</p>

# Fyre SwiftUI StoreKit

An add-on for [Fyre SwiftUI](https://github.com/fyre-project/fyre-swiftui) that lets its pages sell something in the App Store, and does nothing without it.

A page can use the views of StoreKit then: a product, a store, the choices of a subscription, and an offer. The names, prices and periods come from the App Store, and the system asks the user before anything is paid. Your app gets the purchase, and the page hears how it ended.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/magazine-iphone-dark.jpg" />
    <img alt="Two subscriptions to a magazine on an iPhone" src="docs/images/magazine-iphone.jpg" width="19%" />
  </picture>
  <img alt="Two subscriptions to a magazine on an iPad" src="docs/images/magazine-ipad.jpg" width="29%" />
  <img alt="Two subscriptions to a magazine on an Apple TV" src="docs/images/magazine-tv.jpg" width="38%" />
  <img alt="Two subscriptions to a magazine on an Apple Vision Pro" src="docs/images/magazine-vision.jpg" width="38%" />
</p>

One page draws all of these, with the views of each system:

```vml
<SubscriptionStoreView groupID="21439203" style="storeButton(.visible, for: .restorePurchases); onInAppPurchaseCompletion(perform: subscribed)">
    <VStack spacing="12" style="foregroundStyle(.white).multilineTextAlignment(.center).padding(32).containerBackground(.indigo.gradient, for: .subscriptionStore)">
        <Image systemName="book.pages.fill" style="font(.system(size: 64))" />
        <Text style="font(.largeTitle).bold()">Hedgerow Dispatch</Text>
        <Text style="font(.title3)">Read every issue, on all your devices</Text>
    </VStack>
</SubscriptionStoreView>
```

## Quick Start

You need an app that already shows its pages with Fyre SwiftUI. Its [Quick Start](https://github.com/fyre-project/fyre-swiftui#quick-start) makes one.

In Xcode, open that app, choose **File > Add Package Dependencies…**, and enter `https://github.com/fyre-project/fyre-swiftui-storekit` with the branch `main`. The target of the app then needs two libraries: **FyreSwiftUI** from fyre-swiftui, which it has already, and **FyreStoreKit** from this package. Register the views before the engine starts, and say what your app does with a purchase:

```swift
import FyreStoreKit
import FyreSwiftUI

let registry = FyreElementRegistry.standard()
registry.registerStoreViews { product, result in
    // The signature of a verified transaction is right.
    guard case .success(.success(.verified(let transaction))) = result else { return }
    library.unlock(product.id)
    await transaction.finish()
}
let engine = FyreEngine(host: host, registry: registry)
```

A page can then sell something:

```vml
<NavigationStack>
    <List style="navigationTitle('Shop'); productViewStyle(.compact); onInAppPurchaseCompletion(perform: bought)">
        <ProductView id="everything">
            <Image systemName="books.vertical.fill" style="font(.title).foregroundStyle(.indigo)" />
        </ProductView>
        <ProductView id="coins">
            <Image systemName="star.circle.fill" style="font(.title).foregroundStyle(.orange)" />
        </ProductView>
    </List>
</NavigationStack>
```

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/shop-iphone-dark.jpg" />
    <img alt="Two products with their prices on an iPhone" src="docs/images/shop-iphone.jpg" width="30%" />
  </picture>
</p>

To try it without the App Store, make a [StoreKit configuration file](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode) with your products in Xcode, and choose it in the scheme of your app.

## What Your App Has to Do

StoreKit gives a purchase to your app, and never to a page. So the function above gets every purchase from every page, with the arguments of `onInAppPurchaseCompletion` in StoreKit. It has to do what it does in every other app:

1. Check the transaction. StoreKit has done that for one that is `.verified`.
2. Unlock what the user has bought.
3. Call `finish()`. Until then, StoreKit gives your app the transaction again at each start.

Some purchases end while no page is there: a parent agrees a day later, or the user buys something on another device. As every app that sells something, yours also has to listen from its start:

```swift
/// The app calls this when it starts.
func listen() async {
    for await case .verified(let transaction) in Transaction.updates {
        // A transaction also comes again when the user gets the money back.
        if transaction.revocationDate == nil { unlock(transaction.productID) } else { lock(transaction.productID) }
        await transaction.finish()
    }
}
```

Without a function, `registerStoreViews()` leaves everything to StoreKit, and a page does not hear of its purchases. If it wants to, the console says what is missing. Do not do that in an app that sells something: on iOS 27.3, with the test store of Xcode, such a purchase only came out of `Transaction.updates` when the app started again. Until then, it was in `Transaction.unfinished`.

## What a Page Hears

| Modifier | The event has |
| --- | --- |
| `onInAppPurchaseStart(perform: started)` | `productID`. The user has pressed the button |
| `onInAppPurchaseCompletion(perform: bought)` | `productID`, and in `result` how it ended |

`result` is one of these:

| `result` | What has happened |
| --- | --- |
| `success` | The user has bought it |
| `pending` | Somebody else has to agree first, such as a parent. The page hears nothing more of it |
| `userCancelled` | The user has changed their mind |
| `failure` | There was no purchase, for example without a network. Also if the signature of the transaction is wrong |

After each start, a page hears exactly one end. It comes when the function of your app has returned, so the page can show what is unlocked now. If that function asks a server, the page waits for it. If the page has removed the element with the modifier meanwhile, the element around it gets the event. If the user has left the page, nobody does, but your app still gets the purchase. Of several elements around a product, only the inner one hears of it.

> [!IMPORTANT]
> An event is no proof that something is paid, because a script can send the same one. A page can say thank you. Only your app unlocks something, and a server that has to know asks the App Store.

## Elements

| Element | Attributes |
| --- | --- |
| `<ProductView>` | `id`, the product. `prefersPromotionalIcon` takes the image from App Store Connect. Its children are the icon, and `template="placeholderIcon"` stands there until the product has loaded |
| `<StoreView>` | `ids="coins,everything"`. The rest is as for a product, with the same icon for each. For different ones, write several `<ProductView>`s |
| `<SubscriptionStoreView>` | `groupID` and `visibleRelationships`, such as `upgrade` or `current,upgrade`, or else `productIDs`, such as `monthly,yearly`. Its children stand above the choices |
| `<SubscriptionOfferView>` | `id`, or `groupID` and `visibleRelationship`, and `useAppIcon`. Its children are the icon. Only on iPhone, iPad and Apple Vision Pro |

On an offline, loading or error screen of the app, all of them are disabled.

## Modifiers

They have the names and the arguments of StoreKit. What a system does not have there, it does not have here either.

- **A product:** `productViewStyle`, `productDescription` and `productIconBorder`.
- **Buttons:** `storeButton(.visible, for: .restorePurchases, .redeemCode)`, and `subscriptionStoreSignInAction(signIn)`, which sends the event `signIn`.
- **The choices of a subscription:** `subscriptionStoreControlStyle(.pagedPicker, placement: .bottomBar)`, `subscriptionStoreControlIcon(icon: :star)`, `subscriptionStoreButtonLabel(.multiline.price)`, `subscriptionStorePickerItemBackground` and `subscriptionStoreControlBackground`.
- **Terms and privacy:** `subscriptionStorePolicyDestination`, with the `url` of a website, such as `URL(string: '/terms')` or `attr(terms)`, or a `destination` in a template, and `subscriptionStorePolicyForegroundStyle`. On an iPhone, a website opens inside of the app.
- **Offers:** `subscriptionOfferViewStyle`, `subscriptionOfferViewButtonVisibility` and `subscriptionOfferViewDetailAction`.

`containerBackground` also knows the places in a `<SubscriptionStoreView>`: `.subscriptionStore`, `.subscriptionStoreHeader` and `.subscriptionStoreFullHeight`. StoreKit has them on iPhone, iPad, Mac and Apple TV. So the first page has no background on an Apple Vision Pro or an Apple Watch, and the console says that there.

```vml
<SubscriptionStoreView productIDs="yearly,monthly"
    style="subscriptionStoreControlStyle(.prominentPicker); subscriptionStorePolicyDestination(url: URL(string: '/terms'), for: .termsOfService);
           subscriptionStorePolicyDestination(for: .privacyPolicy, destination: :privacy)">
    <Text style="font(.title).containerBackground(.blue.gradient, for: .subscriptionStoreHeader)">Read everything</Text>
    <Text template="privacy">We keep nothing about you.</Text>
</SubscriptionStoreView>
```

## What Your App Writes Around the Page

Some modifiers of StoreKit ask a function about each product, such as `inAppPurchaseOptions`, `preferredSubscriptionOffer` and `subscriptionPromotionalOffer`. A page has none, so your app writes them around its `FyreView`. They then count for all products in its pages.

Do not write `onInAppPurchaseCompletion` there. Apple's documentation says that only the innermost one gets a purchase, but on iOS 27.3 all of them do. The function that you give to `registerStoreViews` gets each purchase once.

## Limits

- **The `ids` of a store are at most 400 products, and the `productIDs` of a subscription at most 20.** From a longer list, a page shows the first ones, and the console says so. StoreKit builds all choices of a subscription at once, and the app stands still meanwhile. So each one costs time, and a few are better than many.
- **A page cannot put its own groups and sections into a `<SubscriptionStoreView>`.** Use two views instead.
- **It cannot open the other sheets of the App Store,** such as the one for a refund.
- **It never gets a product, a transaction or a receipt.**

## Versions

The library follows Fyre SwiftUI: Swift 6.4 (Xcode 27) or later, and version 26 or later of iOS, iPadOS, macOS, tvOS, watchOS and visionOS. Nothing is released yet, and every change on `main` can break your code.

## Links

- [Fyre SwiftUI](https://github.com/fyre-project/fyre-swiftui): the client, with its [Discussions](https://github.com/fyre-project/fyre-swiftui/discussions) for questions and ideas
- [Write an Add-on Library](https://github.com/fyre-project/fyre-swiftui/blob/main/Sources/FyreSwiftUI/FyreSwiftUI.docc/WritingALibrary.md): how to make one for another framework
- [AGENTS.md](AGENTS.md): the rules for the code
