import UIKit
import os

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    private static let focusLogger = Logger(subsystem: "com.example.uikit-a11y-benchmark", category: "A11yFocus")

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        installFocusLogger()
        return true
    }

    // MARK: - VoiceOver focus logger (console only)

    /// Logs every VoiceOver focus change so the focused element can be read
    /// from the console instead of inferred from the highlight rectangle
    /// (which is ambiguous when the element is under a bar or off screen).
    /// Observes only; adds nothing to the accessibility hierarchy. The Flutter
    /// twin logs the same thing from `onSemanticsActionEvent`, tag `[A11yFocus]`.
    private func installFocusLogger() {
        NotificationCenter.default.addObserver(
            forName: UIAccessibility.elementFocusedNotification,
            object: nil,
            queue: .main
        ) { notification in
            let element = notification.userInfo?[UIAccessibility.focusedElementUserInfoKey] as AnyObject?
            let label = (element?.accessibilityLabel ?? nil) ?? ""
            let value = (element?.accessibilityValue ?? nil) ?? ""
            let traits = element?.accessibilityTraits.rawValue ?? 0
            let kind = element.map { String(describing: type(of: $0)) } ?? "nil"
            let frame = element?.accessibilityFrame ?? .zero
            let message = String(
                format: "[A11yFocus] %@ label=\"%@\" value=\"%@\" traits=0x%llx frame=(%.0f,%.0f %.0fx%.0f)",
                kind, label, value, traits, frame.origin.x, frame.origin.y, frame.width, frame.height
            )
            Self.focusLogger.info("\(message, privacy: .public)")
            print(message)
        }
    }

    // MARK: UISceneSession Lifecycle

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}
