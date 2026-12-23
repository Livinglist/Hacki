import ActivityKit
import BackgroundTasks
import Flutter
import UIKit

@MainActor
final class ThreadActivityController: NSObject {
    private let taskID = "com.livinglist.hacki.thread-refresh"
    private var thread: [String: Any]?

    func isReturning(to url: URL) -> Bool {
        guard let id = thread?["id"] as? Int else { return false }
        return url == ThreadActivityAttributes.storyURL(id)
    }

    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: .main) { task in
            let work = Task { @MainActor in
                var success = true
                defer { task.setTaskCompleted(success: success && !Task.isCancelled) }
                guard !Task.isCancelled, UIApplication.shared.applicationState == .background else { return }
                self.scheduleRefresh()
                do {
                    try await ThreadRefresh.refresh()
                } catch {
                    success = false
                    NSLog("Could not refresh thread activity: %@", error.localizedDescription)
                }
            }
            task.expirationHandler = { work.cancel() }
        }

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(start), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(scheduleRefresh), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(end), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    func connect(_ messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "hacki/thread_activity", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            guard call.method == "setThread" else {
                result(FlutterMethodNotImplemented)
                return
            }
            self?.thread = call.arguments as? [String: Any]
            result(nil)
        }
    }

    // ActivityKit needs a foreground app. Waiting for Flutter's paused event
    // would be too late to request an activity.
    @objc private func start() {
        guard let thread, let id = thread["id"] as? Int, let title = thread["title"] as? String,
              let options = thread["options"] as? [String: Any],
              ActivityAuthorizationInfo().areActivitiesEnabled,
              ThreadActivity.activities.isEmpty else { return }

        let now = Date()
        let attributes = ThreadActivityAttributes(storyID: id, title: String(title.prefix(150)), startedAt: now)
        let content = attributes.content(.init(
            newCount: 0,
            author: thread["author"] as? String,
            preview: thread["preview"] as? String,
            checkedAt: now
        ))
        do {
            _ = try ThreadActivity.request(attributes: attributes, content: content, pushType: nil)
            UserDefaults.standard.set(options, forKey: ThreadRefresh.optionsKey)
        } catch {
            NSLog("Could not start thread activity: %@", error.localizedDescription)
        }
    }

    @objc private func scheduleRefresh() {
        guard let activity = ThreadActivity.activities.first, activity.attributes.expiresAt > .now else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = min(Date().addingTimeInterval(900), activity.attributes.expiresAt)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // The refresh button still works when Background App Refresh is off.
            NSLog("Could not schedule thread refresh: %@", error.localizedDescription)
        }
    }

    @objc private func end() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        UserDefaults.standard.removeObject(forKey: ThreadRefresh.optionsKey)
        for activity in ThreadActivity.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
