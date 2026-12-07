import UIKit

/// Opens the main app from the share extension. `extensionContext.open` doesn't work in Share
/// extensions, so this walks the responder chain to the host `UIApplication` and calls
/// `openURL:options:completionHandler:` through the Objective-C runtime (that API is marked
/// unavailable to extensions at compile time). Fragile across iOS versions: design.md §13 risk 1.
enum AppOpener {
    private typealias OpenURLFunction = @convention(c) (
        AnyObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?
    ) -> Void

    /// Calls `completion` exactly once on the main queue, with false if the app couldn't be opened.
    /// Gives up after a second if the system never answers.
    @MainActor
    static func open(_ url: URL, from responder: UIResponder, completion: @escaping @MainActor (Bool) -> Void) {
        var finished = false
        let finish: @MainActor (Bool) -> Void = { success in
            guard !finished else { return }
            finished = true
            completion(success)
        }

        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var current: UIResponder? = responder
        while let candidate = current {
            if let application = candidate as? UIApplication, application.responds(to: selector),
               let implementation = application.method(for: selector) {
                let openURL = unsafeBitCast(implementation, to: OpenURLFunction.self)
                let handler: @convention(block) (Bool) -> Void = { success in
                    DispatchQueue.main.async { finish(success) }
                }
                openURL(application, selector, url as NSURL, NSDictionary(), handler)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { finish(false) }
                return
            }
            current = candidate.next
        }
        finish(false)
    }
}
