import Foundation
import SwiftUI

/// Decodes JSON strings, ints, or doubles cleanly into String (matching backend dynamic types).
struct FlexString: Codable, Hashable, Sendable {
    let value: String

    init(_ value: String = "") {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = ""
        } else if let s = try? container.decode(String.self) {
            value = s
        } else if let i = try? container.decode(Int.self) {
            value = String(i)
        } else if let d = try? container.decode(Double.self) {
            value = d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d)
        } else if let b = try? container.decode(Bool.self) {
            value = b ? "true" : "false"
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

struct UserSession: Codable, Sendable {
    var serverUrl: String
    var accessToken: String
    var userId: String
    var username: String
    var deviceId: String

    var isLoggedIn: Bool {
        !accessToken.isEmpty && !userId.isEmpty && !serverUrl.isEmpty
    }
}

struct AuthUserObj: Codable, Sendable {
    let Id: String?
    let Name: String?
}

struct JellyfinAuthResponse: Codable, Sendable {
    let AccessToken: String?
    let User: AuthUserObj?
}

struct GenericOkResponse: Codable, Sendable {
    let ok: Bool?
    let error: String?
    let message: String?
}

struct CatalogItem: Codable, Identifiable, Hashable, Sendable {
    var uid: String?
    var id: String?
    var type: String?
    var title: String?
    var original_title: String?
    var year: FlexString?
    var poster: String?
    var backdrop: String?
    var rating: FlexString?
    var overview: String?
    var genres: [String]?
    var shiki_id: FlexString?
    var imdb_id: FlexString?
    var tmdb_id: FlexString?
    var aniliberty_alias: String?
    var episodes_total: FlexString?
    var local_id: String?
    var on_tv: Bool?
    var badge: String?
    var shiki_watched: Int?
    var in_my_list: Bool?

    var stableUid: String {
        if let u = uid, !u.isEmpty { return u }
        if let i = id, !i.isEmpty { return i }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    var displayTitle: String { title ?? original_title ?? "Без названия" }
    var yearText: String { year?.value ?? "" }
    var ratingText: String { rating?.value ?? "" }
    var shikiIdText: String { shiki_id?.value ?? "" }

    var typeDisplay: String {
        switch type {
        case "anime": return "Аниме"
        case "series": return "Сериал"
        default: return "Фильм"
        }
    }
}

struct CatalogSection: Codable, Identifiable, Sendable {
    var id: String
    var title: String
    var items: [CatalogItem]
}

struct CatalogResponse: Codable, Sendable {
    var ok: Bool?
    var sections: [CatalogSection]?
    var items: [CatalogItem]?
    var has_more: Bool?
}

struct SearchResponse: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
}

struct FavoritesResponse: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
}

struct ExtrasPayload: Codable, Sendable {
    var ok: Bool?
    var trailer_url: String?
    var backdrop: String?
    var genres: [String]?
    var runtime: String?
    var director: String?
    var cast: [String]?
    var franchise: [CatalogItem]?
    var similar: [CatalogItem]?
}

struct AniSegment: Codable, Hashable, Sendable {
    var start: Double
    var stop: Double
}

struct AniEpisode: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(ordinal)_\(name ?? "")" }
    var ordinal: Int
    var name: String?
    var preview: String?
    var streams: [String: String]
    var opening: AniSegment?
    var ending: AniSegment?
}

struct AniLibertySource: Codable, Hashable, Sendable {
    var name: String?
    var alias: String?
    var description: String?
    var episodes: [AniEpisode]
}

struct TorrentRelease: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(title)_\(seeders ?? 0)_\(size ?? 0)" }
    var title: String
    var indexer: String?
    var is_ru: Bool?
    var is_3d: Bool?
    var seeders: Int?
    var size: Int64?
    var quality: String?
    var voices: [String]?
    var magnet_url: String?
    var download_url: String?
}

struct SourcesResponse: Codable, Sendable {
    var ok: Bool?
    var shiki_id: FlexString?
    var aniliberty: AniLibertySource?
    var torrents: [TorrentRelease]?
}

struct TorrentFileEntry: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var name: String
    var size: Int64
    var season: Int?
    var episode: Int?
}

struct TorrentOpenResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var hash: String
    var title: String?
    var files: [TorrentFileEntry]
}

struct AudioTrackInfo: Codable, Identifiable, Hashable, Sendable {
    var id: Int { audio_index ?? index ?? 0 }
    var index: Int?
    var audio_index: Int?
    var codec: String?
    var language: String?
    var lang: String?
    var title: String?
    var label: String?

    var resolvedIndex: Int { audio_index ?? index ?? 0 }
    var displayLabel: String {
        if let l = label, !l.isEmpty { return l }
        if let t = title, !t.isEmpty { return t }
        return "Дорожка #\(resolvedIndex + 1)"
    }
}

struct SubtitleTrackInfo: Codable, Identifiable, Hashable, Sendable {
    var id: Int { sub_index ?? index ?? 0 }
    var index: Int?
    var sub_index: Int?
    var codec: String?
    var language: String?
    var lang: String?
    var title: String?
    var label: String?

    var resolvedIndex: Int { sub_index ?? index ?? 0 }
    var isAssCodec: Bool {
        let c = (codec ?? "").lowercased()
        return c == "ass" || c == "ssa"
    }
    var displayLabel: String {
        if let l = label, !l.isEmpty { return l }
        if let t = title, !t.isEmpty { return t }
        return "Субтитры #\(resolvedIndex + 1)"
    }
}

struct StreamStartResponse: Codable, Sendable {
    var ok: Bool?
    var mode: String?
    var url: String
    var duration: Double?
    var seek_offset: Double?
    var session_id: String?
    var audio_index: Int?
    var audio_tracks: [AudioTrackInfo]?
    var subtitle_tracks: [SubtitleTrackInfo]?
    var hw_encoder: String?
    var transcode_quality: String?
}

struct ContinuePlaybackData: Codable, Hashable, Sendable {
    var ani_index: Int?
    var ani_quality: String?
    var tor_hash: String?
    var tor_magnet: String?
    var tor_dl_url: String?
    var tor_title: String?
    var tor_file_id: Int?
    var tor_file_name: String?
    var tor_audio_index: Int?
}

struct ContinueWatchingEntry: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(uid)_\(episode_num ?? 0)" }
    var uid: String
    var item: CatalogItem?
    var title: String?
    var subtitle: String?
    var mode: String?
    var episode_num: Int?
    var position_sec: Double?
    var position: Double?
    var duration: Double?
    var playback: ContinuePlaybackData?

    var resolvedPos: Double { position_sec ?? position ?? 0.0 }
    var resolvedTitle: String { item?.title ?? title ?? "Без названия" }
}

struct ContinueResponse: Codable, Sendable {
    var ok: Bool?
    var items: [ContinueWatchingEntry]?
}

struct UserPrefsPayload: Codable, Sendable {
    var voice: String?
    var quality: String?
    var prefer_original_sub: Bool?
}

struct UserPrefsResponse: Codable, Sendable {
    var ok: Bool?
    var prefs: UserPrefsPayload?
}

struct WatchPartyParticipant: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
}

struct WatchPartyPlayback: Codable, Hashable, Sendable {
    var ani_index: Int?
    var ani_quality: String?
    var hash: String?
    var file_id: Int?
    var title: String?
    var item_id: String?
}

struct WatchPartyState: Codable, Sendable {
    var ok: Bool?
    var code: String?
    var is_host: Bool?
    var mode: String?
    var episode_num: Int?
    var position_sec: Double?
    var paused: Bool?
    var revision: Int?
    var item: CatalogItem?
    var playback: WatchPartyPlayback?
    var participants: [WatchPartyParticipant]?
}

struct HandoffEntry: Codable, Sendable {
    var item: CatalogItem?
    var mode: String?
    var episode_num: Int?
    var position_sec: Double?
    var playback: WatchPartyPlayback?
    var source_device: String?
}

struct HandoffResponse: Codable, Sendable {
    var ok: Bool?
    var handoff: HandoffEntry?
}

struct OfflinePrepareResponse: Codable, Sendable {
    var ok: Bool?
    var job_id: String?
    var status: String?
    var progress: Double?
    var error: String?
    var download_url: String?
    var subtitle_url: String?
    var filename: String?
}

struct OfflineDownloadItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var groupKey: String
    var uid: String
    var title: String
    var subtitle: String
    var type: String
    var episodeNum: Int
    var mode: String
    var localFileName: String
    var subFileName: String
    var posterUrl: String
    var status: String // "QUEUED" | "PREPARING" | "DOWNLOADING" | "PAUSED" | "COMPLETED" | "FAILED"
    var stage: String
    var progress: Double
    var resumePosSec: Double
    var durationSec: Double
    var needsSync: Bool
    var addedAt: TimeInterval
    var error: String
    // Spec fields for pause/resume
    var sourceUrl: String
    var torrentHash: String
    var torrentFileId: Int
    var itemId: String
    var quality: String
}

struct PlayerLaunch: Identifiable, Hashable, Sendable {
    let id = UUID()
    var item: CatalogItem
    var mode: String // "aniliberty" | "torrent" | "local" | "offline"
    var streamUrl: String
    var title: String
    var subtitle: String
    var episodeNum: Int?
    var durationSec: Double
    var resumePosSec: Double
    var seekOffsetSec: Double
    var sessionId: String
    var audioIndex: Int
    var subIndex: Int
    var audioTracks: [AudioTrackInfo]
    var subtitleTracks: [SubtitleTrackInfo]
    var aniliberty: AniLibertySource?
    var aniIndex: Int
    var aniQuality: String
    var torrentHash: String
    var torrentFiles: [TorrentFileEntry]
    var torrentFileId: Int?
    var transcodeQuality: String
    var offlineId: String
    var offlineSubPath: String
    var offlineGroup: [OfflineDownloadItem]
    var offlineIndex: Int
}

struct SubCue: Identifiable, Hashable, Sendable {
    let id = UUID()
    var startSec: Double
    var endSec: Double
    var text: String
    var align: Int = 2
    var posX: Double? = nil
    var posY: Double? = nil
    var colorHex: String = ""
    var bold: Bool = false
    var italic: Bool = false
}

enum SubtitleParser {
    static func parseTimestamp(_ raw: String) -> Double? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .split(separator: " ").first.map(String.init) ?? ""
        let parts = clean.split(separator: ":").compactMap { Double($0) }
        if parts.count == 2 {
            return parts[0] * 60.0 + parts[1]
        } else if parts.count == 3 {
            return parts[0] * 3600.0 + parts[1] * 60.0 + parts[2]
        }
        return nil
    }

    static func parseVtt(_ text: String) -> [SubCue] {
        guard !text.isEmpty else { return [] }
        let normalized = text
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let blocks = normalized.components(separatedBy: "\n\n")
        var cues: [SubCue] = []
        for block in blocks {
            let lines = block.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard let arrowIdx = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let timeLine = lines[arrowIdx]
            let segs = timeLine.components(separatedBy: "-->")
            guard segs.count >= 2,
                  let s = parseTimestamp(segs[0]),
                  let e = parseTimestamp(segs[1]),
                  e > s else { continue }
            let bodyRaw = lines.dropFirst(arrowIdx + 1).joined(separator: "\n")
            let cleaned = bodyRaw.replacingOccurrences(of: "<[^>]+>|\\{\\\\[^}]+\\}", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                cues.append(SubCue(startSec: s, endSec: e, text: cleaned))
            }
        }
        return cues
    }

    private static func assColorToHex(_ raw: String) -> String {
        guard let r = raw.range(of: "&H([0-9A-Fa-f]{2,8})", options: .regularExpression) else { return "" }
        var hex = String(raw[r]).dropFirst(2).uppercased()
        if hex.count == 8 { hex = String(hex.dropFirst(2)) }
        while hex.count < 6 { hex = "0" + hex }
        let arr = Array(hex)
        return "#\(arr[4])\(arr[5])\(arr[2])\(arr[3])\(arr[0])\(arr[1])"
    }

    static func parseAss(_ text: String) -> [SubCue] {
        guard !text.isEmpty else { return [] }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var section = ""
        var resX = 1920.0
        var resY = 1080.0
        var styleFmt: [String] = []
        var evtFmt: [String] = []
        var styles: [String: (Int, String, Bool, Bool)] = [:]
        var cues: [SubCue] = []

        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix(";") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).lowercased()
                continue
            }
            if section == "script info" {
                if line.lowercased().hasPrefix("playresx:"), let v = Double(line.dropFirst(9).trimmingCharacters(in: .whitespaces)), v > 0 { resX = v }
                if line.lowercased().hasPrefix("playresy:"), let v = Double(line.dropFirst(9).trimmingCharacters(in: .whitespaces)), v > 0 { resY = v }
            } else if section == "v4+ styles" || section == "v4 styles" {
                if line.lowercased().hasPrefix("format:") {
                    styleFmt = line.dropFirst(7).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                } else if line.lowercased().hasPrefix("style:") && !styleFmt.isEmpty {
                    let vals = line.dropFirst(6).split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
                    var m: [String: String] = [:]
                    for (idx, k) in styleFmt.enumerated() where idx < vals.count { m[k] = vals[idx] }
                    let sName = (m["name"] ?? "").isEmpty ? "Default" : (m["name"] ?? "Default")
                    let al = Int(m["alignment"] ?? "2") ?? 2
                    let clr = assColorToHex(m["primarycolour"] ?? m["primarycolor"] ?? "")
                    let bld = m["bold"] == "-1" || m["bold"] == "1"
                    let itl = m["italic"] == "-1" || m["italic"] == "1"
                    styles[sName] = (al, clr, bld, itl)
                }
            } else if section == "events" {
                if line.lowercased().hasPrefix("format:") {
                    evtFmt = line.dropFirst(7).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                } else if line.lowercased().hasPrefix("dialogue:") && !evtFmt.isEmpty {
                    let rest = line.dropFirst(9).trimmingCharacters(in: .whitespaces)
                    var parts: [String] = []
                    var curStart = rest.startIndex
                    for _ in 0..<(evtFmt.count - 1) {
                        if let comma = rest[curStart...].firstIndex(of: ",") {
                            parts.append(String(rest[curStart..<comma]).trimmingCharacters(in: .whitespaces))
                            curStart = rest.index(after: comma)
                        } else {
                            break
                        }
                    }
                    parts.append(String(rest[curStart...]).trimmingCharacters(in: .whitespaces))
                    var ev: [String: String] = [:]
                    for (idx, k) in evtFmt.enumerated() where idx < parts.count { ev[k] = parts[idx] }
                    guard let s = parseTimestamp(ev["start"] ?? ""),
                          let e = parseTimestamp(ev["end"] ?? ""),
                          e > s else { continue }
                    let st = styles[ev["style"] ?? "Default"] ?? styles["Default"]
                    var align = st?.0 ?? 2
                    var color = st?.1 ?? ""
                    var bold = st?.2 ?? false
                    var italic = st?.3 ?? false
                    var posX: Double? = nil
                    var posY: Double? = nil
                    var draw = false
                    let rawTxt = ev["text"] ?? ""
                    if let rx = try? NSRegularExpression(pattern: "\\{([^}]*)\\}") {
                        let ns = rawTxt as NSString
                        for match in rx.matches(in: rawTxt, range: NSRange(location: 0, length: ns.length)) {
                            let tok = ns.substring(with: match.range(at: 1))
                            if let m = tok.range(of: "\\\\an([1-9])", options: .regularExpression) {
                                align = Int(String(tok[m]).dropFirst(3)) ?? align
                            }
                            if let prx = try? NSRegularExpression(pattern: "\\\\pos\\(\\s*([0-9.+-]+)\\s*,\\s*([0-9.+-]+)\\s*\\)"),
                               let pm = prx.firstMatch(in: tok, range: NSRange(location: 0, length: (tok as NSString).length)) {
                                let tNs = tok as NSString
                                if let x = Double(tNs.substring(with: pm.range(at: 1))),
                                   let y = Double(tNs.substring(with: pm.range(at: 2))) {
                                    posX = min(0.96, max(0.04, x / resX))
                                    posY = min(0.95, max(0.05, y / resY))
                                }
                            }
                            if let cm = tok.range(of: "\\\\1?c(&H[0-9A-Fa-f]+&?)", options: .regularExpression) {
                                color = assColorToHex(String(tok[cm]))
                            }
                            if tok.contains("\\b1") { bold = true }
                            if tok.contains("\\b0") { bold = false }
                            if tok.contains("\\i1") { italic = true }
                            if tok.contains("\\i0") { italic = false }
                            if tok.contains("\\p1") { draw = true }
                        }
                    }
                    if draw { continue }
                    let cleanTxt = rawTxt
                        .replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
                        .replacingOccurrences(of: "\\N", with: "\n")
                        .replacingOccurrences(of: "\\n", with: "\n")
                        .replacingOccurrences(of: "\\h", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanTxt.isEmpty {
                        cues.append(SubCue(startSec: s, endSec: e, text: cleanTxt, align: align, posX: posX, posY: posY, colorHex: color, bold: bold, italic: italic))
                    }
                }
            }
        }
        return cues
    }
}

func formatBytesShort(_ bytes: Int64) -> String {
    guard bytes > 0 else { return "" }
    let gb = Double(bytes) / 1_073_741_824.0
    if gb >= 1.0 { return String(format: "%.2f ГБ", gb) }
    let mb = Double(bytes) / 1_048_576.0
    return String(format: "%.0f МБ", mb)
}

func formatSecondsClock(_ sec: Double) -> String {
    let s = max(0, Int(sec.isFinite ? sec : 0))
    let h = s / 3600
    let m = (s % 3600) / 60
    let r = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
}

extension Color {
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
