import CommonplaceCore
import SwiftUI

/// Every pushable screen. Each tab drives its stack with a typed path of these, so
/// pushes from links and from callbacks (chips, clip strip) land in one ordered stack.
enum Route: Hashable {
    case capture(Capture)
    case clip(Clip)
    case collection(CommonplaceCore.Collection)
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

/// A NavigationStack bound to its own Navigator, with the shared destinations registered.
struct RoutedStack<Root: View>: View {
    @State private var navigator = Navigator()
    @ViewBuilder let root: () -> Root

    var body: some View {
        NavigationStack(path: $navigator.path) {
            root()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .capture(let capture): CaptureDetailView(capture: capture)
                    case .clip(let clip): ClipDetailView(clip: clip)
                    case .collection(let collection): CollectionContents(collection: collection)
                    }
                }
        }
        .environment(navigator)
    }
}
