import SwiftUI
import UIKit
import UserNotifications
import Combine

@MainActor
final class RestTimer: ObservableObject {
    static let shared = RestTimer()
    @Published private(set) var remaining: Int = 0
    @Published private(set) var isRunning = false

    private var ticker: AnyCancellable?
    private var lifecycle: AnyCancellable?
    private let center = UNUserNotificationCenter.current()
    private let notificationID = "gymstats.rest.timer"

    private init() {
        UNUserNotificationCenter.current().delegate = RestNotificationDelegate.shared
        restore()
        lifecycle = NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reconcileDeliveredNotification() }
        reconcileDeliveredNotification()
        ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.tick() }
    }

    private func reconcileDeliveredNotification() {
        center.getDeliveredNotifications { [weak self] notifications in
            guard notifications.contains(where: { $0.request.identifier == self?.notificationID }) else { return }
            UserDefaults.standard.set(true, forKey: "restTimerNoticeSent")
        }
    }

    func start() {
        guard UserDefaults.standard.bool(forKey: "restTimerEnabled") else { cancel(); return }
        let duration = max(1, UserDefaults.standard.integer(forKey: "restDuration"))
        let lead = max(0, UserDefaults.standard.integer(forKey: "restNoticeLead"))
        let end = Date().addingTimeInterval(TimeInterval(duration))
        UserDefaults.standard.set(end.timeIntervalSince1970, forKey: "restTimerEnd")
        UserDefaults.standard.set(false, forKey: "restTimerNoticeSent")
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [notificationID])
        let fireAfter = max(1, duration - min(lead, duration - 1))
        scheduleNotice(after: fireAfter)
        isRunning = true
        remaining = duration
    }

    func cancel() {
        UserDefaults.standard.removeObject(forKey: "restTimerEnd")
        UserDefaults.standard.set(false, forKey: "restTimerNoticeSent")
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        isRunning = false
        remaining = 0
    }

    private func restore() {
        let end = UserDefaults.standard.double(forKey: "restTimerEnd")
        guard end > Date().timeIntervalSince1970 else { return }
        isRunning = true
        remaining = max(0, Int(ceil(end - Date().timeIntervalSince1970)))
        if UserDefaults.standard.bool(forKey: "restTimerNoticeSent") {
            return
        }
    }

    private func tick() {
        guard isRunning else { return }
        let end = UserDefaults.standard.double(forKey: "restTimerEnd")
        let left = max(0, Int(ceil(end - Date().timeIntervalSince1970)))
        remaining = left
        // La notificación local programada por iOS es la única alerta.
        // No se sustituye por ningún aviso dentro de la interfaz.
        if left == 0 { isRunning = false }
    }

    private func scheduleNotice(after seconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "GymStats · Descanso"
        let lead = max(0, UserDefaults.standard.integer(forKey: "restNoticeLead"))
        content.body = lead == 0 ? "Tu descanso ha terminado." : "Quedan \(lead) segundos de descanso."
        content.sound = .default
        let request = UNNotificationRequest(identifier: notificationID, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false))
        center.add(request)
    }

    func requestNotificationPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
}

final class RestNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RestNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // iOS también muestra el banner cuando GymStats está en primer plano.
        if notification.request.identifier == "gymstats.rest.timer" {
            UserDefaults.standard.set(true, forKey: "restTimerNoticeSent")
        }
        completionHandler([.banner, .sound, .list])
    }
}
