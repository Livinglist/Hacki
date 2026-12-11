import Flutter
import SwiftUI
import Translation
import UIKit

/// Apple owns the language models and any permission/download UI. A session is
/// only used inside its SwiftUI translationTask; retaining it outside that task
/// would outlive the view that gives it permission to translate.
@MainActor
final class NativeTranslationBridge {
    private struct Request {
        let id = UUID()
        let text: String
        let targetLanguage: String
        let result: FlutterResult
    }

    private let channel: FlutterMethodChannel
    private var pending: [Request] = []
    private var active: Request?
    private var host: UIViewController?
    private var availabilityTask: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?

    init(binaryMessenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(
            name: "hacki/translation",
            binaryMessenger: binaryMessenger
        )
        channel.setMethodCallHandler { [weak self] call, result in
            Task { @MainActor in
                guard let self else {
                    result(FlutterError(
                        code: "UNAVAILABLE",
                        message: "Translation is unavailable.",
                        details: nil
                    ))
                    return
                }
                self.handle(call, result: result)
            }
        }
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.cancelAll() }
        }
    }

    deinit {
        if let backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
        }
    }

    private var isAvailable: Bool {
        // Apple Translation requires a physical device, including for installed
        // language models. Keep the simulator usable without attempting a task.
        #if targetEnvironment(simulator)
        return false
        #else
        if #available(iOS 18.0, *) { return true }
        return false
        #endif
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isAvailable":
            result(isAvailable)
        case "translate":
            guard isAvailable else {
                result(FlutterError(
                    code: "UNAVAILABLE",
                    message: "Translation requires iOS 18 or later on a physical device.",
                    details: nil
                ))
                return
            }
            guard let args = call.arguments as? [String: Any],
                  let text = args["text"] as? String,
                  let language = args["targetLanguage"] as? String,
                  !language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                result(FlutterError(
                    code: "INVALID_ARGUMENTS",
                    message: "Translation requires text and a target language.",
                    details: nil
                ))
                return
            }
            // Preserve BCP 47 script/region subtags, including zh-Hant. Apple
            // checks the exact pair below; do not silently map it to zh-Hans.
            let target = language.replacingOccurrences(of: "_", with: "-")
            if text.isEmpty || Locale.Language(identifier: target).languageCode?.identifier == "en" {
                result(text)
                return
            }
            pending.append(Request(
                text: text,
                targetLanguage: target,
                result: result
            ))
            startNext()
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func startNext() {
        guard active == nil, !pending.isEmpty else { return }
        let request = pending.removeFirst()
        active = request
        guard #available(iOS 18.0, *) else { return }

        availabilityTask = Task { [weak self] in
            let source = Locale.Language(identifier: "en")
            let target = Locale.Language(identifier: request.targetLanguage)
            let status = await LanguageAvailability().status(from: source, to: target)
            guard let self, !Task.isCancelled, self.active?.id == request.id else { return }
            switch status {
            case .installed, .supported:
                self.attachHost(for: request, source: source, target: target)
            case .unsupported:
                self.finish(request.id, value: FlutterError(
                    code: "UNSUPPORTED_LANGUAGE",
                    message: "This translation language is not supported on this device.",
                    details: request.targetLanguage
                ))
            @unknown default:
                self.finish(request.id, value: FlutterError(
                    code: "UNSUPPORTED_LANGUAGE",
                    message: "This translation language is not supported on this device.",
                    details: request.targetLanguage
                ))
            }
        }
    }

    @available(iOS 18.0, *)
    private func attachHost(for request: Request, source: Locale.Language, target: Locale.Language) {
        guard let parent = Self.activeViewController() else {
            finish(request.id, value: FlutterError(
                code: "UNAVAILABLE",
                message: "Open Hacki to translate comments.",
                details: nil
            ))
            return
        }
        let view = TranslationTaskView(text: request.text, source: source, target: target) { [weak self] value in
            // Let translationTask return before removing its view/session.
            DispatchQueue.main.async { self?.finish(request.id, value: value) }
        }
        let controller = UIHostingController(rootView: view)
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        controller.view.accessibilityElementsHidden = true
        parent.addChild(controller)
        controller.view.frame = parent.view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        parent.view.addSubview(controller.view)
        controller.didMove(toParent: parent)
        host = controller
    }

    private func finish(_ id: UUID, value: Any) {
        guard let request = active, request.id == id else { return }
        active = nil
        availabilityTask = nil
        removeHost()
        request.result(value)
        startNext()
    }

    private func removeHost() {
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
    }

    private func cancelAll() {
        availabilityTask?.cancel()
        availabilityTask = nil
        let requests = (active.map { [$0] } ?? []) + pending
        active = nil
        pending.removeAll()
        removeHost()
        for request in requests {
            request.result(FlutterError(
                code: "CANCELLED",
                message: "Translation was cancelled when Hacki entered the background.",
                details: nil
            ))
        }
    }

    private static func activeViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        var controller = window?.rootViewController
        while let current = controller {
            if let presented = current.presentedViewController {
                controller = presented
            } else if let navigation = current as? UINavigationController,
                      let visible = navigation.visibleViewController {
                controller = visible
            } else if let tabs = current as? UITabBarController,
                      let selected = tabs.selectedViewController {
                controller = selected
            } else {
                break
            }
        }
        return controller
    }
}

@available(iOS 18.0, *)
private struct TranslationTaskView: View {
    let text: String
    let source: Locale.Language
    let target: Locale.Language
    let completion: (Any) -> Void

    var body: some View {
        Color.clear
            .translationTask(source: source, target: target) { session in
                do {
                    // This can display Apple's language-model permission sheet.
                    try await session.prepareTranslation()
                    let response = try await session.translate(text)
                    try Task.checkCancellation()
                    await MainActor.run { completion(response.targetText) }
                } catch {
                    let code = error is CancellationError ? "CANCELLED" : "TRANSLATION_FAILED"
                    await MainActor.run {
                        completion(FlutterError(
                            code: code,
                            message: error.localizedDescription,
                            details: nil
                        ))
                    }
                }
            }
            .onDisappear {
                completion(FlutterError(
                    code: "CANCELLED",
                    message: "Translation was cancelled.",
                    details: nil
                ))
            }
    }
}
