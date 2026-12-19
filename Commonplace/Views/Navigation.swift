import CommonplaceCore
import SwiftUI

enum LibraryPalette {
    static let paper = Color.white
    static let surface = Color.white
}

extension View {
    func libraryBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(LibraryPalette.paper.ignoresSafeArea())
    }

    /// An OK alert shown while `message` is set; dismissing it clears the message.
    func errorAlert(_ title: LocalizedStringKey, message: Binding<String?>) -> some View {
        alert(
            title,
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } }),
            presenting: message.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }
}

/// Every pushable screen. Each tab drives its stack with a typed path of these, so
/// pushes from links and from callbacks (chips, clip strip) land in one ordered stack.
enum Route: Hashable {
    case capture(Capture)
    case clip(Clip)
    case collection(CommonplaceCore.Collection)
    case collectionSearch(CommonplaceCore.Collection)

    var collectionContext: CommonplaceCore.Collection? {
        switch self {
        case .collection(let collection), .collectionSearch(let collection): collection
        default: nil
        }
    }
}

/// One tab's navigation path, shared with its screens through the environment.
@Observable
final class Navigator {
    private(set) var highlightedClipID: UUID?
    var path: [Route] = [] {
        didSet {
            if path != oldValue { highlightedClipID = nil }
        }
    }

    func open(_ route: Route) {
        path.append(route)
    }

    /// Return to the source and highlight the clip on its Source Map.
    func showSource(of clip: Clip) {
        guard let capture = clip.capture else { return }
        if path.count >= 2, path[path.count - 2] == .capture(capture) {
            path.removeLast()
        } else {
            path.append(.capture(capture))
        }
        highlightedClipID = clip.id
    }
}

/// Captures requested by `commonplace://` URLs, waiting for the stack that accepts deep links to show them.
@Observable
final class DeepLinkRouter {
    var pendingCapture: Capture?
}

/// A NavigationStack bound to its own Navigator, with the shared destinations registered.
struct RoutedStack<Root: View>: View {
    /// Only one stack (Inbox) takes deep links: it replaces its path with the requested capture.
    var acceptsDeepLinks = false
    @ViewBuilder let root: () -> Root
    @State private var navigator = Navigator()
    @Environment(DeepLinkRouter.self) private var deepLinks: DeepLinkRouter?

    var body: some View {
        NavigationStack(path: $navigator.path) {
            root()
                .libraryBackground()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .capture(let capture): CaptureDetailView(capture: capture).libraryBackground()
                    case .clip(let clip): ClipDetailView(clip: clip).libraryBackground()
                    case .collection(let collection): CollectionContents(collection: collection).libraryBackground()
                    case .collectionSearch(let collection): SearchScreen(collection: collection).libraryBackground()
                    }
                }
        }
        .environment(navigator)
        .onChange(of: deepLinks?.pendingCapture?.id, initial: true) {
            guard acceptsDeepLinks, let deepLinks, let capture = deepLinks.pendingCapture else { return }
            deepLinks.pendingCapture = nil
            navigator.path = [.capture(capture)]
        }
    }
}
