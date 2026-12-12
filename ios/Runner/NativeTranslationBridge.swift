import Flutter
import SwiftUI
import Translation
import UIKit

private struct TranslationBatch: Sendable {
    let id: UUID
    let texts: [String]
}

/// Apple owns the models and their permission/download UI. The SwiftUI task
/// keeps its session alive while consuming batches; the bridge never retains a
/// TranslationSession or uses one after its hosting view disappears.
@MainActor
final class NativeTranslationBridge {
    private struct Request {
        let id = UUID()
        let texts: [String]
        let targetLanguage: String
        let failureEpoch: Int
        var inactiveRecoveries = 0
        let returnsSingleText: Bool
        let result: FlutterResult
    }

    private struct SessionContext {
        let id: UUID
        let targetLanguage: String
        let failureEpoch: Int
        let continuation: AsyncStream<TranslationBatch>.Continuation
        var taskStarted = false
        var wasInactive = false
    }

    private let channel: FlutterMethodChannel
    private var pending: [Request] = []
    private var active: Request?
    private var context: SessionContext?
    private var failedPreparations: [String: FlutterError] = [:]
    private var failureEpoch = 0
    private var inactiveEpoch = 0
    private var activeSubmissionEpoch = 0
    private var host: UIViewController?
    private var availabilityTask: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var inactiveObserver: NSObjectProtocol?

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
            // The observer is delivered on the main queue. Cancel synchronously
            // before suspension rather than deferring cleanup until resume.
            MainActor.assumeIsolated { self?.cancelAll() }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.startNext() }
        }
        inactiveObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.markInactive() }
        }
    }

    deinit {
        if let backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
        if let inactiveObserver {
            NotificationCenter.default.removeObserver(inactiveObserver)
        }
    }

    private var isAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if #available(iOS 18.0, *) { return true }
        return false
        #endif
    }

    // Check the same pair for the picker and the session without downloading models.
    @available(iOS 18.0, *)
    private static func supportsTranslation(
        from source: Locale.Language, to target: Locale.Language
    ) async -> Bool {
        switch await LanguageAvailability().status(from: source, to: target) {
        case .installed, .supported:
            return true
        case .unsupported:
            return false
        @unknown default:
            return false
        }
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isAvailable":
            result(isAvailable)
        case "isLanguageSupported":
            guard isAvailable,
                  let args = call.arguments as? [String: Any],
                  let language = args["targetLanguage"] as? String,
                  !language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  #available(iOS 18.0, *)
            else {
                result(false)
                return
            }
            let identifier = language.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "_", with: "-")
            Task { @MainActor in
                let supported = await Self.supportsTranslation(
                    from: Locale.Language(identifier: "en"),
                    to: Locale.Language(identifier: identifier)
                )
                result(supported)
            }
        case "resetFailures":
            // Explicit retry/re-enable can ask Apple to prepare a denied pair
            // again; queued comments after one denial must not each prompt.
            failureEpoch += 1
            failedPreparations.removeAll()
            result(nil)
        case "translate", "translateBatch":
            guard isAvailable else {
                result(FlutterError(
                    code: "UNAVAILABLE",
                    message: "Translation requires iOS 18 or later on a physical device.",
                    details: nil
                ))
                return
            }
            guard UIApplication.shared.applicationState != .background else {
                result(FlutterError(
                    code: "CANCELLED",
                    message: "Translation is paused while Hacki is in the background.",
                    details: nil
                ))
                return
            }
            let returnsSingleText = call.method == "translate"
            guard let args = call.arguments as? [String: Any],
                  let language = args["targetLanguage"] as? String,
                  !language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                invalidArguments(result)
                return
            }
            let texts: [String]
            if returnsSingleText, let text = args["text"] as? String {
                texts = [text]
            } else if !returnsSingleText, let batch = args["texts"] as? [String] {
                texts = batch
            } else {
                invalidArguments(result)
                return
            }
            // Bound batches independently of Dart callers. The legacy String
            // method keeps its input contract; Dart still chunks prose at 3000.
            if !returnsSingleText && (texts.count > 32 ||
                texts.reduce(0, { $0 + $1.utf16.count }) > 16000) {
                invalidArguments(result)
                return
            }
            // Preserve BCP 47 script/region subtags, including zh-Hant. Apple
            // checks the exact pair; never silently map it to zh-Hans.
            let target = language.replacingOccurrences(of: "_", with: "-")
            if texts.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ||
                Locale.Language(identifier: target).languageCode?.identifier == "en" {
                if returnsSingleText {
                    result(texts.first ?? "")
                } else {
                    result(texts)
                }
                return
            }
            if let error = failedPreparations[target] {
                result(error)
                return
            }
            pending.append(Request(
                texts: texts,
                targetLanguage: target,
                failureEpoch: failureEpoch,
                returnsSingleText: returnsSingleText,
                result: result
            ))
            startNext()
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func invalidArguments(_ result: FlutterResult) {
        result(FlutterError(
            code: "INVALID_ARGUMENTS",
            message: "Translation requires a target language and at most 32 texts, " +
                "16000 UTF-16 units per batch.",
            details: nil
        ))
    }

    private func startNext() {
        // Inactive includes system permission UI. Hold work until active rather
        // than returning a quiet failure that Dart would have no reason to retry.
        guard UIApplication.shared.applicationState == .active,
              active == nil, !pending.isEmpty else { return }
        let request = pending.removeFirst()
        active = request
        activeSubmissionEpoch = inactiveEpoch
        if let error = failedPreparations[request.targetLanguage] {
            failActive(request.id, error: error)
            return
        }
        if context?.targetLanguage == request.targetLanguage,
           context?.failureEpoch == failureEpoch, host != nil {
            submitActiveBatch()
            return
        }
        guard #available(iOS 18.0, *) else {
            failActive(request.id, error: FlutterError(
                code: "UNAVAILABLE",
                message: "Translation requires iOS 18 or later.",
                details: nil
            ))
            return
        }
        availabilityTask = Task { [weak self] in
            let source = Locale.Language(identifier: "en")
            let target = Locale.Language(identifier: request.targetLanguage)
            let supported = await Self.supportsTranslation(from: source, to: target)
            guard let self, !Task.isCancelled, self.active?.id == request.id else { return }
            self.availabilityTask = nil
            if UIApplication.shared.applicationState == .inactive {
                self.parkActive(request.id)
                return
            }
            if UIApplication.shared.applicationState == .background {
                self.cancelAll()
                return
            }
            if supported {
                self.attachHost(for: request, source: source, target: target)
            } else {
                self.failUnsupportedLanguage(request)
            }
        }
    }

    @available(iOS 18.0, *)
    private func attachHost(for request: Request, source: Locale.Language, target: Locale.Language) {
        if UIApplication.shared.applicationState == .inactive {
            parkActive(request.id)
            return
        }
        if UIApplication.shared.applicationState == .background {
            cancelAll()
            return
        }
        guard let parent = Self.activeViewController() else {
            failActive(request.id, error: FlutterError(
                code: "UNAVAILABLE",
                message: "Open Hacki to translate comments.",
                details: nil
            ))
            return
        }
        // A different pair replaces an idle session only after its active
        // request completed. Finish the old stream before removing its view.
        removeContext()
        let id = UUID()
        let batches = AsyncStream<TranslationBatch>.makeStream(
            bufferingPolicy: .bufferingOldest(1)
        )
        context = SessionContext(
            id: id,
            targetLanguage: request.targetLanguage,
            failureEpoch: failureEpoch,
            continuation: batches.continuation
        )
        let view = TranslationTaskView(
            source: source,
            target: target,
            batches: batches.stream,
            taskStarted: { [weak self] in self?.beginTask(id) ?? false },
            translated: { [weak self] requestID, texts in
                self?.completeBatch(contextID: id, requestID: requestID, texts: texts)
            },
            preparationFailed: { [weak self] error in self?.failPreparation(id, error: error) },
            failed: { [weak self] error in self?.taskFailed(id, error: error) },
            disappeared: { [weak self] in self?.hostDisappeared(id) }
        )
        let controller = UIHostingController(rootView: view)
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        controller.view.accessibilityElementsHidden = true
        host = controller
        parent.addChild(controller)
        controller.view.frame = parent.view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        parent.view.addSubview(controller.view)
        controller.didMove(toParent: parent)
        submitActiveBatch()
    }

    private func beginTask(_ id: UUID) -> Bool {
        guard var current = context, current.id == id else { return false }
        if UIApplication.shared.applicationState == .inactive {
            parkContext(id)
            return false
        }
        if UIApplication.shared.applicationState == .background {
            cancelAll()
            return false
        }
        guard !current.taskStarted else {
            // A restarted SwiftUI task must not consume the same stream beside
            // its predecessor or retain work tied to an abandoned session.
            if current.wasInactive {
                parkContext(id)
            } else {
                failContext(id, error: FlutterError(
                    code: "CANCELLED",
                    message: "The translation task restarted.",
                    details: nil
                ))
            }
            return false
        }
        current.taskStarted = true
        context = current
        return true
    }

    private func submitActiveBatch() {
        guard let request = active, let current = context,
              current.targetLanguage == request.targetLanguage else { return }
        switch current.continuation.yield(TranslationBatch(id: request.id, texts: request.texts)) {
        case .enqueued:
            break
        case .dropped, .terminated:
            failContext(current.id, error: FlutterError(
                code: "CANCELLED",
                message: "The translation task is no longer available.",
                details: nil
            ))
        @unknown default:
            failContext(current.id, error: FlutterError(
                code: "CANCELLED",
                message: "The translation task is no longer available.",
                details: nil
            ))
        }
    }

    private func completeBatch(contextID: UUID, requestID: UUID, texts: [String]) {
        guard context?.id == contextID, let request = active,
              request.id == requestID else { return }
        guard texts.count == request.texts.count else {
            failContext(contextID, error: FlutterError(
                code: "TRANSLATION_FAILED",
                message: "The translator returned an invalid batch response.",
                details: nil
            ))
            return
        }
        if UIApplication.shared.applicationState == .active,
           activeSubmissionEpoch == inactiveEpoch, var current = context {
            // A batch started before the interruption can return after resume;
            // only a newer successful batch proves the session recovered.
            current.wasInactive = false
            context = current
        }
        active = nil
        if request.returnsSingleText {
            request.result(texts.first ?? "")
        } else {
            request.result(texts)
        }
        startNext()
    }

    private func failActive(_ id: UUID, error: FlutterError) {
        guard let request = active, request.id == id else { return }
        active = nil
        availabilityTask = nil
        request.result(error)
        startNext()
    }

    private func failUnsupportedLanguage(_ request: Request) {
        let error = FlutterError(
            code: "UNSUPPORTED_LANGUAGE",
            message: "This translation language is not supported on this device.",
            details: request.targetLanguage
        )
        if request.failureEpoch == failureEpoch {
            failedPreparations[request.targetLanguage] = error
        }
        failActive(request.id, error: error)
    }

    private func failContext(_ id: UUID, error: FlutterError) {
        guard let current = context, current.id == id else { return }
        removeContext()
        // A failed/denied preparation must not repeatedly prompt for every
        // queued batch of the same language. Other language requests can proceed.
        // A retry/reset can arrive while old preparation is still finishing.
        // Preserve requests admitted after that context's retry boundary.
        var failed = pending.filter {
            $0.targetLanguage == current.targetLanguage && $0.failureEpoch <= current.failureEpoch
        }
        pending.removeAll {
            $0.targetLanguage == current.targetLanguage && $0.failureEpoch <= current.failureEpoch
        }
        if let request = active, request.targetLanguage == current.targetLanguage,
           request.failureEpoch <= current.failureEpoch {
            failed.insert(request, at: 0)
            active = nil
        }
        for request in failed { request.result(error) }
        startNext()
    }

    private func failPreparation(_ id: UUID, error: FlutterError) {
        guard let current = context, current.id == id else { return }
        if UIApplication.shared.applicationState == .background {
            cancelAll()
            return
        }
        if error.code == "CANCELLED",
           UIApplication.shared.applicationState == .inactive || current.wasInactive {
            parkContext(id)
            return
        }
        if current.failureEpoch == failureEpoch {
            failedPreparations[current.targetLanguage] = error
        }
        failContext(id, error: error)
    }

    private func taskFailed(_ id: UUID, error: FlutterError) {
        guard let current = context, current.id == id else { return }
        if UIApplication.shared.applicationState == .background {
            cancelAll()
        } else if UIApplication.shared.applicationState == .inactive || current.wasInactive {
            parkContext(id)
        } else {
            failContext(id, error: error)
        }
    }

    private func parkActive(_ id: UUID) {
        guard let request = active, request.id == id else { return }
        availabilityTask = nil
        active = nil
        pending.insert(request, at: 0)
    }

    private func parkContext(_ id: UUID) {
        guard let current = context, current.id == id else { return }
        availabilityTask?.cancel()
        availabilityTask = nil
        if var request = active {
            if request.targetLanguage == current.targetLanguage, current.taskStarted {
                guard request.inactiveRecoveries == 0 else {
                    // Permission UI may itself cause inactive/disappearance.
                    // Never reopen it forever: an explicit retry resets work.
                    failPreparation(id, error: FlutterError(
                        code: "TRANSLATION_FAILED",
                        message: "Translation was interrupted. Please retry.",
                        details: nil
                    ))
                    return
                }
                request.inactiveRecoveries += 1
            }
            active = nil
            pending.insert(request, at: 0)
        }
        removeContext()
        startNext()
    }

    private func markInactive() {
        inactiveEpoch += 1
        guard var current = context else { return }
        current.wasInactive = true
        context = current
    }

    private func removeContext() {
        let continuation = context?.continuation
        context = nil
        continuation?.finish()
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
    }

    private func hostDisappeared(_ id: UUID) {
        guard let current = context, current.id == id else { return }
        if UIApplication.shared.applicationState == .background {
            cancelAll()
        } else if UIApplication.shared.applicationState == .inactive || current.wasInactive {
            parkContext(id)
        } else {
            cancelAll(message: "Translation was cancelled when its view disappeared.")
        }
    }

    private func cancelAll(message: String = "Translation was cancelled when Hacki entered the background.") {
        availabilityTask?.cancel()
        availabilityTask = nil
        let requests = (active.map { [$0] } ?? []) + pending
        active = nil
        pending.removeAll()
        failureEpoch += 1
        failedPreparations.removeAll()
        removeContext()
        for request in requests {
            request.result(FlutterError(code: "CANCELLED", message: message, details: nil))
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

private enum InvalidTranslationResponse: LocalizedError {
    case invalidBatch

    var errorDescription: String? {
        "The translator returned an invalid batch response."
    }
}

@available(iOS 18.0, *)
@MainActor
private struct TranslationTaskView: View {
    let source: Locale.Language
    let target: Locale.Language
    let batches: AsyncStream<TranslationBatch>
    let taskStarted: @MainActor () -> Bool
    let translated: @MainActor (UUID, [String]) -> Void
    let preparationFailed: @MainActor (FlutterError) -> Void
    let failed: @MainActor (FlutterError) -> Void
    let disappeared: @MainActor () -> Void

    var body: some View {
        Color.clear
            .translationTask(source: source, target: target) { session in
                guard await taskStarted() else { return }
                do {
                    try Task.checkCancellation()
                    // Prepare once per hosting task, preserving Apple's model
                    // permission/download sheet on a cold language pair.
                    try await session.prepareTranslation()
                } catch {
                    await preparationFailed(FlutterError(
                        code: Task.isCancelled ? "CANCELLED" : "TRANSLATION_FAILED",
                        message: error.localizedDescription,
                        details: nil
                    ))
                    return
                }
                for await batch in batches {
                    do {
                        try Task.checkCancellation()
                        let indices = batch.texts.indices.filter {
                            !batch.texts[$0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        }
                        let requests = indices.map {
                            TranslationSession.Request(
                                sourceText: batch.texts[$0],
                                clientIdentifier: String($0)
                            )
                        }
                        let responses = try await session.translations(from: requests)
                        try Task.checkCancellation()
                        guard responses.count == requests.count else {
                            throw InvalidTranslationResponse.invalidBatch
                        }
                        var texts = batch.texts
                        var expected = Set(indices)
                        // Apple promises request order; also validate/map IDs so
                        // a missing, duplicate or unexpected result cannot put
                        // one fragment's translation into another fragment.
                        for response in responses {
                            guard let id = response.clientIdentifier,
                                  let index = Int(id),
                                  id == String(index),
                                  expected.remove(index) != nil,
                                  !response.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            else { throw InvalidTranslationResponse.invalidBatch }
                            texts[index] = response.targetText
                        }
                        guard expected.isEmpty else { throw InvalidTranslationResponse.invalidBatch }
                        await translated(batch.id, texts)
                    } catch {
                        await failed(FlutterError(
                            code: Task.isCancelled ? "CANCELLED" : "TRANSLATION_FAILED",
                            message: error.localizedDescription,
                            details: nil
                        ))
                        return
                    }
                }
                // A cancelled consumer can end its AsyncStream iteration without
                // throwing. Release any held Flutter callback in that case too.
                await failed(FlutterError(
                    code: "CANCELLED",
                    message: "The translation task ended.",
                    details: nil
                ))
            }
            .onDisappear {
                disappeared()
            }
    }
}
