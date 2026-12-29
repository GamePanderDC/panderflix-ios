import Foundation

final class SessionStore {
    static let defaultServer = "https://kino.gamepander.ru"
    private let d = UserDefaults.standard

    var deviceId: String {
        if let id = d.string(forKey: "pf_ios_dev_id"), !id.isEmpty { return id }
        let fresh = UUID().uuidString
        d.set(fresh, forKey: "pf_ios_dev_id")
        return fresh
    }

    func loadSession() -> UserSession {
        UserSession(
            serverUrl: d.string(forKey: "pf_server_url") ?? Self.defaultServer,
            accessToken: d.string(forKey: "pf_token") ?? "",
            userId: d.string(forKey: "pf_user_id") ?? "",
            username: d.string(forKey: "pf_username") ?? "",
            deviceId: deviceId
        )
    }

    func saveSession(_ s: UserSession) {
        d.set(s.serverUrl, forKey: "pf_server_url")
        d.set(s.accessToken, forKey: "pf_token")
        d.set(s.userId, forKey: "pf_user_id")
        d.set(s.username, forKey: "pf_username")
    }

    func clearSession() {
        d.removeObject(forKey: "pf_token")
        d.removeObject(forKey: "pf_user_id")
        d.removeObject(forKey: "pf_username")
    }

    var autoSkip: Bool {
        get { d.bool(forKey: "pf_auto_skip") }
        set { d.set(newValue, forKey: "pf_auto_skip") }
    }

    var smartAutoDeleteWatched: Bool {
        get { d.bool(forKey: "pf_smart_del") }
        set { d.set(newValue, forKey: "pf_smart_del") }
    }

    var smartAutoDownloadNext: Bool {
        get { d.bool(forKey: "pf_smart_next") }
        set { d.set(newValue, forKey: "pf_smart_next") }
    }

    var wifiOnlyDownloads: Bool {
        get { d.bool(forKey: "pf_wifi_only") }
        set { d.set(newValue, forKey: "pf_wifi_only") }
    }

    var smartDownloadsWifi: Bool {
        get { d.bool(forKey: "pf_smart_downloads_wifi") }
        set { d.set(newValue, forKey: "pf_smart_downloads_wifi") }
    }

    var defaultVoice: String {
        get { d.string(forKey: "pf_def_voice") ?? "" }
        set { d.set(newValue, forKey: "pf_def_voice") }
    }

    var defaultQuality: String {
        get { d.string(forKey: "pf_def_quality") ?? "" }
        set { d.set(newValue, forKey: "pf_def_quality") }
    }

    var preferOrigSub: Bool {
        get { d.bool(forKey: "pf_def_orig_sub") }
        set { d.set(newValue, forKey: "pf_def_orig_sub") }
    }

    var defaultTranscodeProfile: String {
        get {
            let v = d.string(forKey: "pf_def_transcode") ?? "auto"
            return v.isEmpty ? "auto" : v
        }
        set { d.set(newValue.isEmpty ? "auto" : newValue, forKey: "pf_def_transcode") }
    }

    var recentSearches: [String] {
        get { d.stringArray(forKey: "pf_recent_searches") ?? [] }
        set { d.set(Array(newValue.prefix(8)), forKey: "pf_recent_searches") }
    }

    var hdAlerts: Set<String> {
        get { Set(d.stringArray(forKey: "pf_hd_alerts") ?? []) }
        set { d.set(Array(newValue), forKey: "pf_hd_alerts") }
    }

    var episodeSubscriptions: Set<String> {
        get { Set(d.stringArray(forKey: "pf_ep_subs") ?? []) }
        set { d.set(Array(newValue), forKey: "pf_ep_subs") }
    }

    func titleAudioPref(_ uid: String) -> Int? {
        let k = "pf_aud_\(uid)"
        return d.object(forKey: k) as? Int
    }

    func setTitleAudioPref(_ uid: String, _ idx: Int) {
        d.set(idx, forKey: "pf_aud_\(uid)")
    }

    func titleSubPref(_ uid: String) -> Int? {
        let k = "pf_sub_\(uid)"
        return d.object(forKey: k) as? Int
    }

    func setTitleSubPref(_ uid: String, _ idx: Int) {
        d.set(idx, forKey: "pf_sub_\(uid)")
    }

    var rx9070AutoEnabled: Bool {
        get {
            if d.object(forKey: "pf_online_rx9070_auto") == nil { return true }
            return d.bool(forKey: "pf_online_rx9070_auto")
        }
        set { d.set(newValue, forKey: "pf_online_rx9070_auto") }
    }

    var aiUpscaleMode: String {
        get {
            let v = d.string(forKey: "pf_ai_mode") ?? "auto"
            return v.isEmpty ? "auto" : v
        }
        set { d.set(newValue.isEmpty ? "auto" : newValue, forKey: "pf_ai_mode") }
    }

    func onlineGpuQuality(isAnime: Bool) -> String {
        let key = isAnime ? "pf_gpu_q_anime" : "pf_gpu_q_film"
        let def = isAnime ? "anime4k_4k" : "fsrcnnx_4k"
        let v = d.string(forKey: key) ?? def
        return v.isEmpty ? def : v
    }

    func setOnlineGpuQuality(isAnime: Bool, _ quality: String) {
        let key = isAnime ? "pf_gpu_q_anime" : "pf_gpu_q_film"
        d.set(quality, forKey: key)
    }

    var rx9070Fps60: Bool {
        get {
            if d.object(forKey: "pf_gpu_fps60") == nil { return true }
            return d.bool(forKey: "pf_gpu_fps60")
        }
        set { d.set(newValue, forKey: "pf_gpu_fps60") }
    }

    var subFontSize: Double {
        get {
            let v = d.double(forKey: "pf_sub_size")
            return v >= 12 ? min(32, v) : 17.0
        }
        set { d.set(min(32, max(12, newValue)), forKey: "pf_sub_size") }
    }

    var subBgAlpha: Double {
        get {
            if d.object(forKey: "pf_sub_bg_alpha") == nil { return 0.55 }
            return min(0.95, max(0.0, d.double(forKey: "pf_sub_bg_alpha")))
        }
        set { d.set(min(0.95, max(0.0, newValue)), forKey: "pf_sub_bg_alpha") }
    }

    var subColorHex: String {
        get {
            let v = d.string(forKey: "pf_sub_color") ?? "#FFFFFF"
            return v.isEmpty ? "#FFFFFF" : v
        }
        set { d.set(newValue.isEmpty ? "#FFFFFF" : newValue, forKey: "pf_sub_color") }
    }

    var ambientLightMode: String {
        get {
            let v = d.string(forKey: "pf_ambient_mode") ?? "vivid"
            return ["vivid", "soft", "off"].contains(v) ? v : "vivid"
        }
        set {
            let clean = ["vivid", "soft", "off"].contains(newValue) ? newValue : "vivid"
            d.set(clean, forKey: "pf_ambient_mode")
        }
    }

    var showRemainingTime: Bool {
        get { d.bool(forKey: "pf_show_remaining") }
        set { d.set(newValue, forKey: "pf_show_remaining") }
    }

    var audioBoostEnabled: Bool {
        get { d.bool(forKey: "pf_audio_boost") }
        set { d.set(newValue, forKey: "pf_audio_boost") }
    }

    var dialogueBoostLevel: Int {
        get {
            if d.object(forKey: "pf_dialogue_boost_lvl") == nil {
                return d.bool(forKey: "pf_audio_boost") ? 1 : 0
            }
            return min(2, max(0, d.integer(forKey: "pf_dialogue_boost_lvl")))
        }
        set {
            let clean = min(2, max(0, newValue))
            d.set(clean, forKey: "pf_dialogue_boost_lvl")
            d.set(clean > 0, forKey: "pf_audio_boost")
        }
    }

    var kidsMode: Bool {
        get { d.bool(forKey: "pf_kids_mode") }
        set { d.set(newValue, forKey: "pf_kids_mode") }
    }

    var kidsPin: String {
        get { d.string(forKey: "pf_kids_pin") ?? "" }
        set { d.set(newValue, forKey: "pf_kids_pin") }
    }

    var ageLimit: Int {
        get { d.integer(forKey: "pf_age_limit") }
        set { d.set(newValue, forKey: "pf_age_limit") }
    }
}
