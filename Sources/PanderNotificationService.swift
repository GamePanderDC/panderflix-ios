import Foundation
import UserNotifications

// MARK: - Automatic Local & Server-Synced Notifications (with Exact MSK New Year 2027)

final class PanderNotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PanderNotificationService()

    var onDeepLink: ((URL) -> Void)?

    private let seenIdsKey = "pf_notif_seen_ids_v1"
    private let eveShownKey = "pf_ny_2027_eve_scheduled_v1"
    private let midnightShownKey = "pf_ny_2027_midnight_scheduled_v1"

    private var mskTimeZone: TimeZone {
        TimeZone(identifier: "Europe/Moscow") ?? TimeZone(secondsFromGMT: 3 * 3600)!
    }

    private override init() {
        super.init()
    }

    func configure() {
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAndScheduleAll(api: PanderFlixAPI?, showTestBanner: Bool = false, completion: ((Bool) -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            guard let self else { return }
            if granted {
                self.scheduleMskHolidayAndWeeklyNotifications()
                if let api {
                    Task { await self.syncServerNotifications(api: api) }
                }
                if showTestBanner {
                    self.postImmediateNotification(
                        id: "pf_test_active_\(Int(Date().timeIntervalSince1970))",
                        title: "Уведомления PanderFlix активны",
                        body: "Автоматические анонсы новых серий и новогоднее поздравление в 00:00 МСК запланированы.",
                        deepLink: "panderflix://wrapped"
                    )
                }
            }
            DispatchQueue.main.async {
                completion?(granted)
            }
        }
    }

    /// Schedules exact Moscow-time (UTC+3) New Year 2027 Eve & Midnight notifications + recurring Friday 19:00 MSK reminder.
    func scheduleMskHolidayAndWeeklyNotifications() {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = mskTimeZone

        let now = Date()
        var eveComps = DateComponents()
        eveComps.timeZone = mskTimeZone
        eveComps.year = 2026
        eveComps.month = 12
        eveComps.day = 31
        eveComps.hour = 20
        eveComps.minute = 30
        eveComps.second = 0

        var midnightComps = DateComponents()
        midnightComps.timeZone = mskTimeZone
        midnightComps.year = 2027
        midnightComps.month = 1
        midnightComps.day = 1
        midnightComps.hour = 0
        midnightComps.minute = 0
        midnightComps.second = 0

        var jan2EndComps = DateComponents()
        jan2EndComps.timeZone = mskTimeZone
        jan2EndComps.year = 2027
        jan2EndComps.month = 1
        jan2EndComps.day = 2
        jan2EndComps.hour = 23
        jan2EndComps.minute = 59

        let eveDate = cal.date(from: eveComps) ?? now
        let midnightDate = cal.date(from: midnightComps) ?? now
        let jan2EndDate = cal.date(from: jan2EndComps) ?? now

        // 1. «С наступающим 2027 годом!» — 2026-12-31 20:30 MSK (or +12s if installed later on Dec 31)
        if !defaults.bool(forKey: eveShownKey) {
            let content = UNMutableNotificationContent()
            content.title = "С наступающим 2027 годом! — PanderFlix 4K"
            content.body = "Откройте свои Киноитоги 2026 — Бегущие по вселенным и включайте новогоднее кино в 4K без рекламы."
            content.sound = .default
            content.userInfo = ["deep_link": "panderflix://wrapped"]

            if now < eveDate {
                let trig = UNCalendarNotificationTrigger(dateMatching: eveComps, repeats: false)
                center.add(UNNotificationRequest(identifier: "pf_ny_2027_eve_msk", content: content, trigger: trig))
            } else if now < midnightDate.addingTimeInterval(-300) {
                defaults.set(true, forKey: eveShownKey)
                let trig = UNTimeIntervalNotificationTrigger(timeInterval: 12, repeats: false)
                center.add(UNNotificationRequest(identifier: "pf_ny_2027_eve_msk", content: content, trigger: trig))
            }
        }

        // 2. «С Новым 2027 годом!» — EXACTLY at 2027-01-01 00:00:00 MSK
        if !defaults.bool(forKey: midnightShownKey) {
            let content = UNMutableNotificationContent()
            content.title = "С Новым 2027 годом! — PanderFlix 4K"
            content.body = "Пусть 2027 год будет таким же ярким, как кино в PanderVision 4K! Желаем громких премьер, уютных вечеров и идеальных 10/10."
            content.sound = .default
            content.userInfo = ["deep_link": "panderflix://wrapped"]

            if now < midnightDate {
                let trig = UNCalendarNotificationTrigger(dateMatching: midnightComps, repeats: false)
                center.add(UNNotificationRequest(identifier: "pf_ny_2027_midnight_msk", content: content, trigger: trig))
            } else if now < jan2EndDate {
                defaults.set(true, forKey: midnightShownKey)
                let trig = UNTimeIntervalNotificationTrigger(timeInterval: 15, repeats: false)
                center.add(UNNotificationRequest(identifier: "pf_ny_2027_midnight_msk", content: content, trigger: trig))
            }
        }

        // 3. Automatic Weekly Friday 19:00 MSK Cinema Evening Reminder
        var fridayComps = DateComponents()
        fridayComps.timeZone = mskTimeZone
        fridayComps.weekday = 6 // Friday in Gregorian calendar
        fridayComps.hour = 19
        fridayComps.minute = 0
        let weeklyContent = UNMutableNotificationContent()
        weeklyContent.title = "Пятничный киносеанс в PanderFlix 4K"
        weeklyContent.body = "Собрали свежие премьеры недели и подборки в PanderVision 4K без рекламы — выбирайте фильм на вечер."
        weeklyContent.sound = .default
        let weeklyTrig = UNCalendarNotificationTrigger(dateMatching: fridayComps, repeats: true)
        center.add(UNNotificationRequest(identifier: "pf_weekly_friday_msk", content: weeklyContent, trigger: weeklyTrig))
    }

    func postImmediateNotification(id: String, title: String, body: String, deepLink: String = "") {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if !deepLink.isEmpty {
            content.userInfo = ["deep_link": deepLink]
        }
        let trig = UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trig))
    }

    /// Syncs unread episode releases & admin announcements from /pf-cinema/api/notifications
    func syncServerNotifications(api: PanderFlixAPI) async {
        guard !api.userSession.accessToken.isEmpty else { return }
        let base = api.userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/pf-cinema/api/notifications") else { return }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue(api.userSession.accessToken, forHTTPHeaderField: "X-Emby-Token")
        req.setValue("PanderFlixIOS", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["notifications"] as? [[String: Any]] else {
            return
        }

        let defaults = UserDefaults.standard
        var seen = Set(defaults.stringArray(forKey: seenIdsKey) ?? [])
        var changed = false
        var posted = 0

        for item in list {
            let nid = (item["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if nid.isEmpty || seen.contains(nid) { continue }
            let isRead = (item["read"] as? Bool) ?? false

            if nid == "ny_2027_eve_msk" && defaults.bool(forKey: eveShownKey) {
                seen.insert(nid); changed = true; continue
            }
            if nid == "ny_2027_midnight_msk" && defaults.bool(forKey: midnightShownKey) {
                seen.insert(nid); changed = true; continue
            }

            seen.insert(nid)
            changed = true
            if isRead || posted >= 3 { continue }

            let title = (item["title"] as? String ?? "").isEmpty ? "PanderFlix 4K" : (item["title"] as? String ?? "")
            let bodyRaw = (item["body"] as? String ?? "").isEmpty ? (item["message"] as? String ?? "") : (item["body"] as? String ?? "")
            let body = bodyRaw.isEmpty ? "Откройте PanderFlix, чтобы посмотреть подробности." : bodyRaw
            let uid = (item["uid"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let urlStr = (item["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var dl = ""
            if urlStr.contains("/wrapped") {
                dl = "panderflix://wrapped"
            } else if !uid.isEmpty {
                dl = "panderflix://watch/\(uid)"
            }

            if nid == "ny_2027_eve_msk" { defaults.set(true, forKey: eveShownKey) }
            if nid == "ny_2027_midnight_msk" { defaults.set(true, forKey: midnightShownKey) }

            postImmediateNotification(id: "pf_srv_\(nid)", title: title, body: body, deepLink: dl)
            posted += 1
        }

        if changed {
            let trimmed = Array(seen.suffix(120))
            defaults.set(trimmed, forKey: seenIdsKey)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier == "pf_ny_2027_eve_msk" {
            UserDefaults.standard.set(true, forKey: eveShownKey)
        } else if notification.request.identifier == "pf_ny_2027_midnight_msk" {
            UserDefaults.standard.set(true, forKey: midnightShownKey)
        }
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if let raw = info["deep_link"] as? String, !raw.isEmpty, let url = URL(string: raw) {
            DispatchQueue.main.async { [weak self] in
                self?.onDeepLink?(url)
            }
        }
        completionHandler()
    }
}
