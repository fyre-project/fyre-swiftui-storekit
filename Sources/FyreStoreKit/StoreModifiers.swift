import FyreBridge
import FyreSwiftUI
import StoreKit
import SwiftUI

extension FyreElementRegistry {
    func registerProductModifiers() {
        registerViewModifier("productViewStyle", isInherited: true) { ProductStyle(style: try $0.value(at: 0, as: PageProductStyle.self).style) }
        registerViewModifier("productDescription", isInherited: true) { ProductDescription(visibility: try $0.value(at: 0)) }
        registerViewModifier("storeButton", isInherited: true) { try StoreButtons($0) }
        #if !os(tvOS) && !os(watchOS)
        registerViewModifier("productIconBorder") { _ in IconBorder() }
        #endif
    }

    func registerSubscriptionModifiers() {
        registerViewModifier("subscriptionStoreControlStyle", isInherited: true) { try ControlStyle($0) }
        registerViewModifier("subscriptionStoreControlIcon", isInherited: true) { ControlIcon(icon: try $0.value("icon")) }
        registerViewModifier("subscriptionStoreSignInAction", isInherited: true) { SignInAction(event: try $0.value(at: 0)) }
        registerViewModifier("subscriptionStorePolicyDestination", isInherited: true, attributeLabels: ["url"]) { try PolicyDestination($0) }
        registerViewModifier("subscriptionStorePolicyForegroundStyle", isInherited: true) {
            PolicyForegroundStyle(primary: try $0.value(at: 0), secondary: try $0.valueIfPresent(at: 1))
        }
        #if !os(tvOS)
        registerViewModifier("subscriptionStoreButtonLabel", isInherited: true) { ButtonLabel(label: try $0.value(at: 0, as: PageButtonLabel.self).label) }
        registerViewModifier("subscriptionStorePickerItemBackground", isInherited: true) {
            PickerItemBackground(style: try $0.value(at: 0), shape: try $0.valueIfPresent("in"))
        }
        #endif
        #if os(iOS) || os(macOS)
        registerViewModifier("subscriptionStoreControlBackground", isInherited: true) { try ControlBackground($0) }
        #endif
        #if os(iOS) || os(macOS) || os(tvOS)
        // The client has this one, but only the places that SwiftUI has without StoreKit. It is asked next if this one throws an error.
        registerViewModifier("containerBackground") { try StoreBackground($0) }
        #endif
    }

    #if os(iOS) || os(visionOS)
    func registerSubscriptionOfferModifiers() {
        registerViewModifier("subscriptionOfferViewStyle", isInherited: true) { OfferStyle(style: try $0.value(at: 0, as: PageOfferStyle.self).style) }
        registerViewModifier("subscriptionOfferViewDetailAction", isInherited: true) { DetailAction(event: try $0.value(at: 0)) }
        registerViewModifier("subscriptionOfferViewButtonVisibility", isInherited: true) {
            OfferButtonVisibility(visibility: try $0.value(at: 0), kind: try $0.value("for", as: PageOfferButton.self))
        }
    }
    #endif
}

extension FyreTemplate {
    /// The elements in the template of the one that has the style. StoreKit shows them inside of another element, or on a sheet.
    @ViewBuilder
    fileprivate func of(_ page: FyreRenderContext) -> some View {
        if let node = page.node { environment(node).environment(\.fyreContext, page) }
    }
}

// MARK: - Products

private enum PageProductStyle: String {
    case automatic, regular
    #if !os(watchOS) && !os(visionOS)
    case compact
    #endif
    #if !os(watchOS) && !os(tvOS)
    case large
    #endif

    @MainActor var style: any ProductViewStyle {
        switch self {
        case .automatic: .automatic
        case .regular: .regular
        #if !os(watchOS) && !os(visionOS)
        case .compact: .compact
        #endif
        #if !os(watchOS) && !os(tvOS)
        case .large: .large
        #endif
        }
    }
}

private struct ProductStyle: ViewModifier {
    let style: any ProductViewStyle

    func body(content: Content) -> some View { styled(content, style) }

    private func styled(_ content: Content, _ style: some ProductViewStyle) -> AnyView { AnyView(content.productViewStyle(style)) }
}

private struct ProductDescription: ViewModifier {
    let visibility: Visibility

    func body(content: Content) -> some View { content.productDescription(visibility) }
}

#if !os(tvOS) && !os(watchOS)
private struct IconBorder: ViewModifier {
    func body(content: Content) -> some View { content.productIconBorder() }
}
#endif

// MARK: - Buttons

private enum PageStoreButton: String {
    case restorePurchases, signIn, policies
    #if !os(tvOS)
    case cancellation
    #endif
    #if !os(tvOS) && !os(watchOS)
    case redeemCode
    #endif

    var kind: StoreButtonKind {
        switch self {
        case .restorePurchases: .restorePurchases
        case .signIn: .signIn
        case .policies: .policies
        #if !os(tvOS)
        case .cancellation: .cancellation
        #endif
        #if !os(tvOS) && !os(watchOS)
        case .redeemCode: .redeemCode
        #endif
        }
    }
}

/// `storeButton(.visible, for: .restorePurchases, .redeemCode)`
private struct StoreButtons: ViewModifier {
    let visibility: Visibility
    let buttons: [StoreButtonKind]

    init(_ arguments: FyreArguments) throws {
        visibility = try arguments.value(at: 0)
        var buttons = [try arguments.value("for", as: PageStoreButton.self)]
        // The first one has a label, and the others follow it.
        while let next = try arguments.valueIfPresent(at: buttons.count + 1, as: PageStoreButton.self) { buttons.append(next) }
        self.buttons = buttons.map(\.kind)
    }

    func body(content: Content) -> some View {
        // Swift cannot give a list to a function that takes its arguments one by one.
        buttons.reduce(AnyView(content)) { AnyView($0.storeButton(visibility, for: $1)) }
    }
}

private struct SignInAction: ViewModifier {
    let event: FyreEventName
    @Environment(\.fyreContext) private var page

    func body(content: Content) -> some View { content.subscriptionStoreSignInAction { page.send(event, isFromUser: true) } }
}

// MARK: - The Choices of a Subscription

/// `subscriptionStoreControlStyle(.pagedPicker, placement: .bottomBar)`
private struct ControlStyle: ViewModifier {
    let style: any SubscriptionStoreControlStyle
    let place: SubscriptionStoreControlPlacementKey?

    init(_ arguments: FyreArguments) throws {
        style = try arguments.value(at: 0, as: PageControlStyle.self).style
        place = try arguments.valueIfPresent("placement", as: PagePlacement.self)?.key
        if let place, !Self.has(place, style) { throw StoreError(errorDescription: "This style cannot stand at that 'placement'.") }
    }

    private static func has<Style: SubscriptionStoreControlStyle>(_ place: SubscriptionStoreControlPlacementKey, _ style: Style) -> Bool {
        Style.Placement(rawValue: place) != nil
    }

    func body(content: Content) -> some View { styled(content, style) }

    private func styled<Style: SubscriptionStoreControlStyle>(_ content: Content, _ style: Style) -> AnyView {
        guard let place, let place = Style.Placement(rawValue: place) else { return AnyView(content.subscriptionStoreControlStyle(style)) }
        return AnyView(content.subscriptionStoreControlStyle(style, placement: place))
    }
}

private struct StoreError: LocalizedError {
    let errorDescription: String?
}

private enum PageControlStyle: String {
    case automatic, buttons
    #if !os(tvOS)
    case picker, pagedPicker
    #endif
    #if !os(tvOS) && !os(watchOS)
    case pagedProminentPicker, compactPicker
    #endif
    #if os(iOS) || os(macOS)
    case prominentPicker
    #endif

    @MainActor var style: any SubscriptionStoreControlStyle {
        switch self {
        case .automatic: .automatic
        case .buttons: .buttons
        #if !os(tvOS)
        case .picker: .picker
        case .pagedPicker: .pagedPicker
        #endif
        #if !os(tvOS) && !os(watchOS)
        case .pagedProminentPicker: .pagedProminentPicker
        case .compactPicker: .compactPicker
        #endif
        #if os(iOS) || os(macOS)
        case .prominentPicker: .prominentPicker
        #endif
        }
    }
}

private enum PagePlacement: String {
    case automatic
    #if os(tvOS)
    case leading, trailing, bottom
    #else
    case scrollView
    #endif
    #if !os(tvOS) && !os(watchOS)
    case bottomBar, buttonsInBottomBar
    #endif

    var key: SubscriptionStoreControlPlacementKey? {
        switch self {
        case .automatic: nil
        #if os(tvOS)
        case .leading: .leading
        case .trailing: .trailing
        case .bottom: .bottom
        #else
        case .scrollView: .scrollView
        #endif
        #if !os(tvOS) && !os(watchOS)
        case .bottomBar: .bottomBar
        case .buttonsInBottomBar: .buttonsInBottomBar
        #endif
        }
    }
}

/// `subscriptionStoreControlIcon(icon: :star)`
private struct ControlIcon: ViewModifier {
    let icon: FyreTemplate
    @Environment(\.fyreContext) private var page

    func body(content: Content) -> some View { content.subscriptionStoreControlIcon { _, _ in icon.of(page) } }
}

#if !os(tvOS)
private struct ButtonLabel: ViewModifier {
    let label: SubscriptionStoreButtonLabel

    func body(content: Content) -> some View { content.subscriptionStoreButtonLabel(label) }
}

/// `.price`, or `.multiline.displayName`
private struct PageButtonLabel: RawRepresentable {
    let rawValue: String
    let label: SubscriptionStoreButtonLabel

    init?(rawValue: String) {
        var label: SubscriptionStoreButtonLabel?
        for name in rawValue.split(separator: ".") {
            switch name {
            case "automatic" where label == nil: label = .automatic
            case "singleLine": label = label?.singleLine ?? .singleLine
            #if !os(watchOS)
            case "multiline": label = label?.multiline ?? .multiline
            #endif
            case "action": label = label?.action ?? .action
            case "displayName": label = label?.displayName ?? .displayName
            case "price": label = label?.price ?? .price
            default: return nil
            }
        }
        guard let label else { return nil }
        self.rawValue = rawValue
        self.label = label
    }
}

private struct PickerItemBackground: ViewModifier {
    let style: AnyShapeStyle
    let shape: AnyShape?

    func body(content: Content) -> some View {
        if let shape {
            content.subscriptionStorePickerItemBackground(style, in: shape)
        } else {
            content.subscriptionStorePickerItemBackground(style)
        }
    }
}
#endif

// MARK: - Backgrounds

#if os(iOS) || os(macOS)
private enum PageBackground: String {
    case automatic, gradientMaterial
    #if os(iOS)
    case gradientMaterialOnScroll
    #endif

    var background: SubscriptionStoreControlBackground {
        switch self {
        case .automatic: .automatic
        case .gradientMaterial: .gradientMaterial
        #if os(iOS)
        case .gradientMaterialOnScroll: .gradientMaterialOnScroll
        #endif
        }
    }
}

/// `subscriptionStoreControlBackground(.gradientMaterial)`, or with any other style: `subscriptionStoreControlBackground(.blue)`
private enum ControlBackground: ViewModifier {
    case ofStore(SubscriptionStoreControlBackground)
    case style(AnyShapeStyle)

    init(_ arguments: FyreArguments) throws {
        if let ofStore = try? arguments.value(at: 0, as: PageBackground.self) {
            self = .ofStore(ofStore.background)
        } else {
            self = .style(try arguments.value(at: 0))
        }
    }

    func body(content: Content) -> some View {
        switch self {
        case .ofStore(let background): content.subscriptionStoreControlBackground(background)
        case .style(let style): content.subscriptionStoreControlBackground(style)
        }
    }
}
#endif

#if os(iOS) || os(macOS) || os(tvOS)
private enum PageContainer: String {
    case subscriptionStore, subscriptionStoreHeader, subscriptionStoreFullHeight

    var place: ContainerBackgroundPlacement {
        switch self {
        case .subscriptionStore: .subscriptionStore
        case .subscriptionStoreHeader: .subscriptionStoreHeader
        case .subscriptionStoreFullHeight: .subscriptionStoreFullHeight
        }
    }
}

/// `containerBackground(.blue, for: .subscriptionStore)`, or with the elements of a template: `containerBackground(for: .subscriptionStore, content: :sky)`
private struct StoreBackground: ViewModifier {
    let style: AnyShapeStyle?
    let place: ContainerBackgroundPlacement
    let alignment: Alignment
    let content: FyreTemplate?
    @Environment(\.fyreContext) private var page

    init(_ arguments: FyreArguments) throws {
        place = try arguments.value("for", as: PageContainer.self).place
        content = try arguments.valueIfPresent("content")
        style = content == nil ? try arguments.value(at: 0) : nil
        alignment = content == nil ? .center : try arguments.valueIfPresent("alignment") ?? .center
    }

    func body(content view: Content) -> some View {
        if let content {
            view.containerBackground(for: place, alignment: alignment) { content.of(page) }
        } else if let style {
            view.containerBackground(style, for: place)
        }
    }
}
#endif

// MARK: - Terms and Privacy

private enum PagePolicy: String {
    case termsOfService, privacyPolicy

    var kind: SubscriptionStorePolicyKind { self == .termsOfService ? .termsOfService : .privacyPolicy }
}

/// An address as a style has it: `URL(string: "/terms")`, as in Swift, or `attr(terms)`, with the address in an attribute of the element.
private enum PolicyAddress {
    case text(String)
    case attribute(FyreAttribute)

    /// `nil` if there is no argument with this label.
    @MainActor
    init?(_ label: String, in arguments: FyreArguments) throws {
        if let url = arguments.callIfPresent(label, named: "URL") {
            self = .text(try url.value("string"))
            return
        }
        do {
            guard let attribute = try arguments.valueIfPresent(label, as: FyreAttribute.self) else { return nil }
            self = .attribute(attribute)
        } catch {
            throw StoreError(errorDescription: "'\(label)' has to be an address, such as URL(string: \"/terms\") or attr(terms).")
        }
    }

    /// The whole address. Without one that a page may use, this is `nil`, and the author of the page reads why.
    @MainActor
    func url(in page: FyreRenderContext) -> URL? {
        switch self {
        case .text(let text): page.url(text, as: .navigation)
        case .attribute(let attribute): page.url(attribute.text(in: page) ?? "", as: .navigation)
        }
    }
}

/// `subscriptionStorePolicyDestination(for: .privacyPolicy, destination: :privacy)`, or `(url: URL(string: "/privacy"), for: .privacyPolicy)`
///
/// On an iPhone, StoreKit opens Safari inside of the app for a `url`, and Safari ends the app over an address that no browser shows.
private struct PolicyDestination: ViewModifier {
    let policy: SubscriptionStorePolicyKind
    let url: PolicyAddress?
    let destination: FyreTemplate?
    @Environment(\.fyreContext) private var page

    init(_ arguments: FyreArguments) throws {
        policy = try arguments.value("for", as: PagePolicy.self).kind
        #if os(tvOS)
        url = nil
        #else
        url = try PolicyAddress("url", in: arguments)
        #endif
        destination = url == nil ? try arguments.value("destination") : nil
    }

    func body(content: Content) -> some View {
        #if os(tvOS)
        content.subscriptionStorePolicyDestination(for: policy) { destination?.of(page) }
        #else
        if let url {
            if let address = url.url(in: page) {
                content.subscriptionStorePolicyDestination(url: address, for: policy)
            } else {
                content
            }
        } else {
            content.subscriptionStorePolicyDestination(for: policy) { destination?.of(page) }
        }
        #endif
    }
}

private struct PolicyForegroundStyle: ViewModifier {
    let primary: AnyShapeStyle
    let secondary: AnyShapeStyle?

    func body(content: Content) -> some View {
        if let secondary {
            content.subscriptionStorePolicyForegroundStyle(primary, secondary)
        } else {
            content.subscriptionStorePolicyForegroundStyle(primary)
        }
    }
}

// MARK: - Offers

#if os(iOS) || os(visionOS)
private enum PageOfferStyle: String {
    case automatic, compact

    @MainActor var style: any SubscriptionOfferViewStyle { self == .compact ? .compact : .automatic }
}

private struct OfferStyle: ViewModifier {
    let style: any SubscriptionOfferViewStyle

    func body(content: Content) -> some View { styled(content, style) }

    private func styled(_ content: Content, _ style: some SubscriptionOfferViewStyle) -> AnyView { AnyView(content.subscriptionOfferViewStyle(style)) }
}

private struct DetailAction: ViewModifier {
    let event: FyreEventName
    @Environment(\.fyreContext) private var page

    func body(content: Content) -> some View {
        content.subscriptionOfferViewDetailAction { page.send(event, isFromUser: true) }
    }
}

private enum PageOfferButton: String {
    case detailLink
}

private struct OfferButtonVisibility: ViewModifier {
    let visibility: Visibility
    /// StoreKit has no other kind.
    let kind: PageOfferButton

    func body(content: Content) -> some View { content.subscriptionOfferViewButtonVisibility(visibility, for: .detailLink) }
}
#endif
