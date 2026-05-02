import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        application.isIdleTimerDisabled = true
        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        NotificationCenter.default.post(name: .touchInstrumentShouldStopAll, object: nil)
        application.isIdleTimerDisabled = false
    }
}

extension Notification.Name {
    static let touchInstrumentShouldStopAll = Notification.Name("touchInstrumentShouldStopAll")
}
