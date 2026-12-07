import SwiftUI
import UIKit

/// UIKit host for the share extension. Saves the shared image to the App Group store as soon as the
/// extension loads (OCR is deferred to the main app, design.md §8), then shows the §7.2 sheet.
final class ShareViewController: UIViewController {
    private let model = ShareModel()
    private var saveTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(
            model: model,
            onLift: { [weak self] in self?.lift() },
            onDone: { [weak self] in self?.done() }
        ))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        saveTask = Task { [model] in await model.save(items) }
    }

    /// Saves the collection/note choices, then closes. If that fails the error stays on screen and the
    /// next tap ("Close") dismisses without retrying, so nothing is filed twice.
    private func done() {
        if model.finishError == nil, !model.commit() { return }
        close()
    }

    /// Hands off to the app's Clip Editor. If the app can't be opened, the capture keeps
    /// `wantsClipOnOpen`, so the editor appears the next time it's opened from the app.
    private func lift() {
        guard let url = model.prepareLift() else { return }
        AppOpener.open(url, from: self) { [weak self] _ in self?.close() }
    }

    private func close() {
        saveTask?.cancel()
        extensionContext?.completeRequest(returningItems: nil)
    }
}
