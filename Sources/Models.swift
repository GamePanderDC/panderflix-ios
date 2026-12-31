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
            if d.truncatingRemainder(dividingBy: 1) == 0 {
                value = String(Int(d))
            } else {
                let rounded = (d * 100.0).rounded() / 100.0
                if rounded.truncatingRemainder(dividingBy: 1) == 0 {
                    value = String(Int(rounded))
                } else {
                    let s = String(format: "%.2f", rounded)
                    value = s.hasSuffix("0") ? String(s.dropLast()) : s
                }
            }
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

struct TranslateWordResponse: Codable, Sendable {
    let ok: Bool?
    let translation: String?
    let text: String?
    let error: String?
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
    var imdb_id: String?
    var tmdb_id: FlexString?
    var aniliberty_alias: String?
    var episodes_total: FlexString?
    var published_episode: FlexString?
    var next_episode: FlexString? = nil
    var air_date: String? = nil
    var episode_title: String? = nil
    var local_id: String?
    var local_cat: String?
    var on_tv: Bool?
    var badge: String?
    var relation: String?
    var shiki_watched: Int?
    var in_my_list: Bool?
    var reason: String? = nil
    var is_top10: Bool? = nil
    var top10_rank: Int? = nil
    var user_status: String? = nil
    var user_score: Int? = nil
    var match_pct: Int? = nil
    var why_match: String? = nil
    var release_date: String? = nil
    var airing_today: Bool? = nil

    var stableUid: String {
        if let u = uid, !u.isEmpty { return u }
        if let lid = local_id, !lid.isEmpty { return "local:\(lid)" }
        if let i = id, !i.isEmpty { return i }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    var displayTitle: String {
        let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let o = (original_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return o.isEmpty ? "Без названия" : o
    }

    var yearText: String { year?.value ?? "" }
    var ratingText: String {
        let n = numericRating
        if n > 0 {
            return String(format: "%.1f", n)
        }
        return (rating?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var shikiIdText: String { shiki_id?.value ?? "" }
    var tmdbIdText: String { tmdb_id?.value ?? "" }
    var episodesTotalText: String { episodes_total?.value ?? "" }
    var publishedEpText: String { published_episode?.value ?? "" }

    var numericRating: Double {
        let raw = (rating?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(raw.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }

    var nonEmptyPoster: String? {
        if let p = poster?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { return p }
        if let b = backdrop?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty { return b }
        return nil
    }

    var nonEmptyBackdrop: String? {
        if let b = backdrop?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty { return b }
        if let p = poster?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { return p }
        return nil
    }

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

struct CatalogFacets: Codable, Sendable {
    var genres: [String]?
    var years: [String]?
}

struct CatalogResponse: Codable, Sendable {
    var ok: Bool?
    var error: String?
    var sections: [CatalogSection]?
    var items: [CatalogItem]?
    var facets: CatalogFacets?
    var has_more: Bool?
}

struct SearchResponse: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
}

struct FavoritesResponse: Codable, Sendable {
    var ok: Bool?
    var favorited: Bool?
    var items: [CatalogItem]?
}

struct ExtrasPayload: Codable, Sendable {
    var ok: Bool?
    var trailer_url: String?
    var trailer_embed: String?
    var backdrop: String?
    var genres: [String]?
    var runtime: String?
    var director: String?
    var cast: [String]?
    var characters: [CharacterRoleInfo]? = nil
    var gallery: GalleryPayload? = nil
    var facts: [String]? = nil
    var franchise: [CatalogItem]?
    var similar: [CatalogItem]?
    var reviews_count: Int? = nil
    var user_reaction: UserReactionInfo? = nil
    var reactions_summary: [String: Int]? = nil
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
    var skip: [String: [Double]]?
    var opening: AniSegment?
    var ending: AniSegment?

    var resolvedOpening: AniSegment? {
        if let opening, opening.stop > opening.start { return opening }
        if let arr = skip?["opening"], arr.count >= 2, arr[1] > arr[0] {
            return AniSegment(start: arr[0], stop: arr[1])
        }
        return nil
    }

    var resolvedEnding: AniSegment? {
        if let ending, ending.stop > ending.start { return ending }
        if let arr = skip?["ending"], arr.count >= 2, arr[1] > arr[0] {
            return AniSegment(start: arr[0], stop: arr[1])
        }
        return nil
    }
}

struct AniLibertySource: Codable, Hashable, Sendable {
    var id: String?
    var name: String?
    var alias: String?
    var description: String?
    var episodes: [AniEpisode]
}

struct TorrentRelease: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(title)_\(seeders ?? 0)_\(size ?? 0)_\(info_hash ?? "")" }
    var title: String
    var indexer: String?
    var is_ru: Bool?
    var is_3d: Bool?
    var is_cam: Bool? = nil
    var seeders: Int?
    var size: Int64?
    var quality: String?
    var voices: [String]?
    var seasons: [Int]?
    var season_all: Bool?
    var ep_range: [Int]? = nil
    var ep_range_label: String? = nil
    var audio_preview: [String]? = nil
    var subs_preview: [String]? = nil
    var magnet_url: String?
    var download_url: String?
    var info_hash: String?
}

struct EmbedStudioInfo: Codable, Hashable, Sendable {
    var team: String?
    var player: String?
    var type: String?
    var embed_url: String?
    var direct_streams: [String: String]?
}

struct EmbedEpisodeInfo: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var number: String?
    var ordinal: Int?
    var name: String?
    var season: Int?
    var embed_url: String? = nil
}

struct EmbedPlayerPack: Codable, Hashable, Sendable {
    var source: String?
    var provider: String? = nil
    var slug: String?
    var title: String?
    var studios: [EmbedStudioInfo]?
    var episodes: [EmbedEpisodeInfo]?
    var studio_episodes: [String: [EmbedEpisodeInfo]]? = nil
}

struct EmbedResolveResponse: Codable, Sendable {
    var ok: Bool?
    var error: String?
    var ep_id: Int?
    var players: [EmbedStudioInfo]?
    var best: EmbedStudioInfo?
}

struct GpuStatusResponse: Codable, Sendable {
    var ok: Bool?
    var online: Bool?
    var gpu: String?
    var name: String?
    var active_jobs: Int?
    var jobs_done: Int?
    var wol_available: Bool? = nil
    var mac: String? = nil
    var wol_host: String? = nil
    var wol_port: Int? = nil
}

struct EmbedStreamResolveResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var error: String?
    var stream_type: String?
    var provider: String?
    var url: String?
    var streams: [String: String]?
    var audio_names: [String]?
    var subtitles: [SubtitleTrackInfo]?
    var duration: Double?
    var embed_url: String?
    var skip_segments: [SkipSegment]? = nil
}

struct TrailerResolveResponse: Codable, Sendable {
    var ok: Bool?
    var yt_id: String?
    var direct_url: String?
    var direct_hls: String?
    var rutube_embed: String?
    var embed_url: String?
}

struct QuickPlayResponse: Codable, Sendable {
    var ok: Bool?
    var error: String?
    var action: String?
    var cw: ContinueWatchingEntry?
    var local_id: String?
    var aniliberty: AniLibertySource?
    var studio: String?
    var embed_players: EmbedPlayerPack?
    var ep_index: Int?
    var resolved_stream: EmbedStreamResolveResponse?
    var hash: String?
    var files: [TorrentFileEntry]?
    var file: TorrentFileEntry?
    var release: TorrentRelease?
    var shiki_id: FlexString?
}

struct SourcesResponse: Codable, Sendable {
    var ok: Bool?
    var unreleased: Bool? = nil
    var unreleased_reason: String? = nil
    var shiki_id: FlexString?
    var aniliberty: AniLibertySource?
    var anime_voices: [AniLibertySource]?
    var embed_players: EmbedPlayerPack?
    var torrents: [TorrentRelease]?
    var fast_dub_badge: String? = nil
    var next_unwatched_ep: Int? = nil
}

struct TorrentFileEntry: Codable, Identifiable, Hashable, Sendable {
    var id: Int
    var name: String
    var path: String?
    var size: Int64
    var season: Int?
    var episode: Int?
}

struct TorrentOpenResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var hash: String
    var title: String?
    var files: [TorrentFileEntry]
    var recommended_file_id: Int? = nil
}

struct TorrentProbeResponse: Codable, Sendable {
    var ok: Bool?
    var hash: String?
    var file_id: Int?
    var audio_preview: [String]?
    var subs_preview: [String]?
}

struct HdAlertResponse: Codable, Sendable {
    var ok: Bool?
    var subscribed: Bool?
    var alerts: [String]?
}

struct EpisodeSubscriptionItem: Codable, Identifiable, Hashable, Sendable {
    var id: String { uid }
    var uid: String
    var title: String?
    var type: String?
    var shiki_id: FlexString?
    var last_ep: Int?
    var episodes_count: Int?
}

struct EpisodeSubscriptionsResponse: Codable, Sendable {
    var ok: Bool?
    var subscriptions: [EpisodeSubscriptionItem]?
}

struct EpisodeSubscriptionToggleResponse: Codable, Sendable {
    var ok: Bool?
    var subscribed: Bool?
    var subscriptions: [EpisodeSubscriptionItem]?
    var error: String?
}

struct FriendTasteMatchResponse: Codable, Sendable {
    var ok: Bool?
    var match_pct: Int?
    var shared_genres: [String]?
    var recommended: [CatalogItem]?
    var error: String?
}

struct SocialMatchItem: Codable, Identifiable, Hashable, Sendable {
    var id: String { uid }
    var uid: String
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
    var tmdb_id: FlexString?
    var imdb_id: String?
    var aniliberty_alias: String?
    var match_users: [String]?
    var is_mutual: Bool?

    func toCatalogItem() -> CatalogItem {
        let joinedUsers = (match_users ?? []).joined(separator: ", ")
        let reasonStr = ((is_mutual == true ? "Взаимно · " : "") + joinedUsers).trimmingCharacters(in: .whitespaces)
        return CatalogItem(
            uid: uid,
            id: uid,
            type: type ?? "movie",
            title: title,
            original_title: original_title,
            year: year,
            poster: poster,
            backdrop: backdrop,
            rating: rating,
            overview: overview,
            genres: genres,
            shiki_id: shiki_id,
            imdb_id: imdb_id,
            tmdb_id: tmdb_id,
            aniliberty_alias: aniliberty_alias,
            reason: reasonStr.isEmpty ? nil : reasonStr
        )
    }
}

struct SocialMatchResponse: Codable, Sendable {
    var ok: Bool?
    var mutual_count: Int?
    var items: [SocialMatchItem]?
}

struct ServerDiskInfo: Codable, Identifiable, Sendable {
    var id: String { drive ?? "disk" }
    var drive: String?
    var free_gb: Double?
    var total_gb: Double?
    var used_pct: Double?
}

struct ServerCacheStats: Codable, Sendable {
    var img_mb: Double?
    var hls_mb: Double?
    var offline_mb: Double?
    var feed_entries: Int?
    var torrent_entries: Int?
    var probe_entries: Int?
}

struct ServerServiceInfo: Codable, Identifiable, Sendable {
    var id: String { name ?? "svc" }
    var name: String?
    var ok: Bool?
}

struct ServerHealthResponse: Codable, Sendable {
    var ok: Bool?
    var disks: [ServerDiskInfo]?
    var caches: ServerCacheStats?
    var torrents_count: Int?
    var hls_sessions: Int?
    var prowlarr_indexers: [String]?
    var services: [ServerServiceInfo]?
}

struct ServerCleanupResponse: Codable, Sendable {
    var ok: Bool?
    var scope: String?
    var torrents_removed: Int?
    var caches_cleared: Int?
}

struct TelegramStatusResponse: Codable, Sendable {
    var ok: Bool?
    var is_admin: Bool?
    var bot_configured: Bool?
    var bot_username: String?
    var chat_id: String?
    var notify_episodes: Bool?
    var notify_downloads: Bool?
    var hd_alerts_count: Int?
}

struct TelegramLinkTokenResponse: Codable, Sendable {
    var ok: Bool?
    var token: String?
    var bot_username: String?
    var deep_link: String?
    var expires_in: Int?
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
    var channels: Int?

    var resolvedIndex: Int { audio_index ?? index ?? 0 }
    var resolvedLang: String { (language?.isEmpty == false ? language : lang) ?? "" }

    var displayLabel: String {
        let baseTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lbl = (label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let langCode = formatLanguageName(resolvedLang)
        let ch = channels ?? 2
        let chText = ch == 8 ? "7.1" : (ch == 6 ? "5.1" : (ch == 2 ? "2.0" : (ch == 1 ? "1.0" : "")))
        let tech = [(codec ?? "").uppercased(), chText].filter { !$0.isEmpty }.joined(separator: " ")

        var parts = ["#\(resolvedIndex + 1)"]
        if !langCode.isEmpty { parts.append(langCode) }
        let chosenTitle = !baseTitle.isEmpty ? baseTitle : ((!lbl.isEmpty && !lbl.hasPrefix("Дорожка ")) ? lbl : "")
        if !chosenTitle.isEmpty && chosenTitle.lowercased() != langCode.lowercased() {
            parts.append(chosenTitle)
        }
        if langCode.isEmpty && chosenTitle.isEmpty {
            parts.append("Аудио")
        }
        if !tech.isEmpty { parts.append(tech) }
        return parts.joined(separator: " · ")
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
    var url: String? = nil
    var forced: Bool?

    var resolvedIndex: Int { sub_index ?? index ?? 0 }
    var resolvedLang: String { (language?.isEmpty == false ? language : lang) ?? "" }

    var isAssCodec: Bool {
        let c = (codec ?? "").lowercased()
        return c == "ass" || c == "ssa"
    }

    var displayLabel: String {
        let langCode = formatLanguageName(resolvedLang)
        var chosenTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if chosenTitle.isEmpty, let lbl = label, !lbl.isEmpty, !lbl.hasPrefix("Субтитры ") {
            chosenTitle = lbl.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Strip internal numeric stream prefixes like "#801 · "
        if let range = chosenTitle.range(of: #"^#\d+\s*[·\-:]\s*"#, options: .regularExpression) {
            chosenTitle.removeSubrange(range)
        }
        if (forced ?? false) && chosenTitle.isEmpty {
            chosenTitle = "Forced"
        }
        var parts: [String] = []
        if !langCode.isEmpty {
            let lowTitle = chosenTitle.lowercased()
            let langAlreadyInTitle = lowTitle.contains(langCode.lowercased())
                || (langCode == "Русский" && (lowTitle.contains("рус") || lowTitle.contains("rus")))
                || (langCode == "Английский" && (lowTitle.contains("eng") || lowTitle.contains("англ")))
            if !langAlreadyInTitle {
                parts.append(langCode)
            }
        }
        if !chosenTitle.isEmpty {
            parts.append(chosenTitle)
        }
        if parts.isEmpty {
            parts.append("Субтитры #\(resolvedIndex + 1)")
        }
        if let c = codec?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
            let up = c.uppercased()
            if up != "WEBVTT" && up != "VTT" {
                parts.append(up)
            }
        }
        return parts.joined(separator: " · ")
    }
}

func formatLanguageName(_ raw: String) -> String {
    let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        .split(separator: "-").first.map(String.init)?
        .split(separator: "_").first.map(String.init) ?? ""
    if clean.isEmpty || ["und", "unk", "none", "zxx", "null"].contains(clean) { return "" }
    let map: [String: String] = [
        "ru": "Русский", "rus": "Русский",
        "en": "Английский", "eng": "Английский",
        "ja": "Японский", "jpn": "Японский",
        "uk": "Украинский", "ukr": "Украинский",
        "ko": "Корейский", "kor": "Корейский",
        "fr": "Французский", "fra": "Французский", "fre": "Французский",
        "de": "Немецкий", "deu": "Немецкий", "ger": "Немецкий",
        "es": "Испанский", "spa": "Испанский",
        "it": "Итальянский", "ita": "Итальянский",
        "zh": "Китайский", "zho": "Китайский", "chi": "Китайский",
        "pl": "Польский", "pol": "Польский",
        "pt": "Португальский", "por": "Португальский",
        "tr": "Турецкий", "tur": "Турецкий",
    ]
    return map[clean] ?? raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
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

struct ShikiRateData: Codable, Sendable {
    var status: String?
    var score: Int?
    var episodes: Int?
}

struct ShikiRateResponse: Codable, Sendable {
    var ok: Bool?
    var linked: Bool?
    var rate: ShikiRateData?
}

struct JellyfinMediaStream: Codable, Identifiable, Hashable, Sendable {
    var id: Int { Index ?? 0 }
    var Index: Int?
    var `Type`: String?
    var Codec: String?
    var Language: String?
    var DisplayTitle: String?
    var IsExternal: Bool?

    var displayLabel: String {
        if let dt = DisplayTitle, !dt.isEmpty { return "#\((Index ?? 0) + 1) · \(dt)" }
        let lang = formatLanguageName(Language ?? "")
        let codec = (Codec ?? "").uppercased()
        let parts = ["#\((Index ?? 0) + 1)", lang, codec].filter { !$0.isEmpty }
        return parts.count > 1 ? parts.joined(separator: " · ") : "#\((Index ?? 0) + 1) · Аудио"
    }
}

struct JellyfinMediaSource: Codable, Sendable {
    var Id: String?
    var Container: String?
    var SupportsDirectPlay: Bool?
    var SupportsDirectStream: Bool?
    var TranscodingUrl: String?
    var RunTimeTicks: Int64?
    var MediaStreams: [JellyfinMediaStream]?
}

struct JellyfinPlaybackInfoResponse: Codable, Sendable {
    var MediaSources: [JellyfinMediaSource]?
}

struct JellyfinItem: Codable, Identifiable, Hashable, Sendable {
    var id: String {
        if let i = Id, !i.isEmpty { return i }
        return "\((Name ?? "").trimmingCharacters(in: .whitespacesAndNewlines))_\(ProductionYear ?? 0)_\(ParentIndexNumber ?? 0)_\(IndexNumber ?? 0)"
    }
    var Id: String?
    var Name: String?
    var OriginalTitle: String?
    var `Type`: String?
    var ProductionYear: Int?
    var CommunityRating: Double?
    var Overview: String?
    var DateCreated: String?
    var ImageTags: [String: String]?
    var BackdropImageTags: [String]?
    var ChildCount: Int?
    var RecursiveItemCount: Int?
    var IndexNumber: Int?
    var ParentIndexNumber: Int?
    var RunTimeTicks: Int64?
}

struct JellyfinItemsResponse: Codable, Sendable {
    var Items: [JellyfinItem]?
    var TotalRecordCount: Int?
}

struct ContinuePlaybackData: Codable, Hashable, Sendable {
    var ani_id: String?
    var ani_title: String?
    var ani_index: Int?
    var ani_quality: String?
    var tor_hash: String?
    var tor_magnet: String?
    var tor_dl_url: String?
    var tor_title: String?
    var tor_file_id: Int?
    var tor_file_name: String?
    var tor_audio_index: Int?
    var embed_ep_id: Int?
    var embed_studio: String?
    var embed_index: Int?
    var embed_url: String?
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
    var ep_finished: Bool? = nil
    var playback: ContinuePlaybackData?
    var torrent_hash: String?
    var torrent_file_id: Int?
    var updated_at: Double?

    var resolvedPos: Double { (position_sec ?? 0.0) > 0 ? (position_sec ?? 0.0) : (position ?? 0.0) }
    var isEpisodeFinished: Bool {
        if ep_finished == true { return true }
        let dur = duration ?? 0.0
        return dur > 60.0 && (resolvedPos >= dur - 12.0 || (resolvedPos / dur) >= 0.92)
    }
    var resolvedTitle: String {
        if let t = title, !t.isEmpty { return t }
        return item?.displayTitle ?? "Без названия"
    }
    var resolvedTorrentHash: String {
        if let th = playback?.tor_hash, !th.isEmpty { return th }
        return torrent_hash ?? ""
    }
    var resolvedTorrentFileId: Int? {
        playback?.tor_file_id ?? torrent_file_id
    }
}

struct ContinueResponse: Codable, Sendable {
    var ok: Bool?
    var items: [ContinueWatchingEntry]?
}

struct UserPrefsPayload: Codable, Sendable {
    var voice: String?
    var quality: String?
    var prefer_original_sub: Bool?
    var transcode_profile: String? = nil
    var balancer_priority: [String]? = nil
    var recent_searches: [String]? = nil
    var hd_alerts: [String]? = nil
    var age_limit: Int? = nil
    var kids_mode: Bool? = nil
    var kids_tier: String? = nil
    var kids_break_minutes: Int? = nil
    var live_tv_m3u: String? = nil
    var live_tv_epg: String? = nil
}

struct ListBadgeInfo: Codable, Hashable, Sendable {
    var status: String?
    var score: Int?

    var shortLabel: String {
        switch status ?? "" {
        case "watching": return "Смотрю"
        case "planned": return "В планах"
        case "completed": return "Просмотрено"
        case "rewatching": return "Пересмотр"
        case "on_hold": return "Отложено"
        case "dropped": return "Брошено"
        default: return ""
        }
    }
}

struct TitleSourcePref: Codable, Hashable, Sendable {
    var mode: String?
    var voice: String?
    var studio: String?
}

struct UserCollection: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var description: String?
    var items: [CatalogItem]?
}

struct CollectionsResponse: Codable, Sendable {
    var ok: Bool?
    var added: Bool?
    var collections: [UserCollection]?
}

struct SkipSegment: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(type):\(Int(start))" }
    var type: String
    var start: Double
    var end: Double
    var label: String?
}

struct SkipSegmentsResponse: Codable, Sendable {
    var ok: Bool?
    var segments: [SkipSegment]?
}

struct CalendarResponse: Codable, Sendable {
    var ok: Bool?
    var today: [CatalogItem]?
    var tomorrow: [CatalogItem]?
    var yesterday: [CatalogItem]?
    var series_upcoming: [CatalogItem]?
    var movies_upcoming: [CatalogItem]? = nil
    var series_on_air: [CatalogItem]? = nil
}

struct PersonInfo: Codable, Hashable, Sendable {
    var name: String
    var photo: String?
    var bio: String?
    var seiyu: String? = nil

    enum CodingKeys: String, CodingKey {
        case name, photo, bio, seiyu
    }

    init(name: String, photo: String? = nil, bio: String? = nil, seiyu: String? = nil) {
        self.name = name
        self.photo = photo
        self.bio = bio
        self.seiyu = seiyu
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = (try? c.decode(String.self, forKey: .name)) ?? ""
        self.photo = try? c.decodeIfPresent(String.self, forKey: .photo)
        self.bio = try? c.decodeIfPresent(String.self, forKey: .bio)
        if let s = try? c.decodeIfPresent(String.self, forKey: .seiyu), !s.isEmpty {
            self.seiyu = s
        } else if let arr = try? c.decodeIfPresent([String].self, forKey: .seiyu), !arr.isEmpty {
            self.seiyu = arr.joined(separator: ", ")
        } else {
            self.seiyu = nil
        }
    }
}

struct PersonCreditsResponse: Codable, Identifiable, Sendable {
    var ok: Bool?
    var person: PersonInfo?
    var items: [CatalogItem]?
    var id: String { person?.name ?? "person" }
}

struct SocialUserCard: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var username: String
    var avatar_url: String?
    var bio: String?
    var is_self: Bool?
    var total: Int?
    var avg_score: Double?
    var collections_count: Int?
    var match_pct: Int?
    var top_items: [CatalogItem]?
}

struct SocialProfilesResponse: Codable, Sendable {
    var ok: Bool?
    var users: [SocialUserCard]?
}

struct PartyReaction: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var user_id: String?
    var name: String?
    var emoji: String?
    var ts: Double?
}

struct UserPrefsResponse: Codable, Sendable {
    var ok: Bool?
    var prefs: UserPrefsPayload?
    var watched: [String: [Int]]?
    var list_badges: [String: ListBadgeInfo]?
    var title_sources: [String: TitleSourcePref]?
    var episode_progress: [String: [String: Double]]?
    var collections: [UserCollection]?
    var altstore_url: String?
}

struct ProfileInfo: Codable, Hashable, Sendable {
    var id: String?
    var username: String?
    var avatar_url: String?
    var bio: String?
    var banner_url: String?
    var view_mode: String?
    var joined_at: String?
    var invited_count: Int? = nil
}

struct ProfileShikiLink: Codable, Hashable, Sendable {
    var linked: Bool?
    var nickname: String?
    var avatar: String?
}

struct ProfileTgLink: Codable, Hashable, Sendable {
    var linked: Bool?
    var chat_id: String?
}

struct ProfileLinks: Codable, Hashable, Sendable {
    var shikimori: ProfileShikiLink?
    var telegram: ProfileTgLink?
}

struct ProfileCounts: Codable, Hashable, Sendable {
    var all: Int?
    var watching: Int?
    var planned: Int?
    var completed: Int?
    var on_hold: Int?
    var dropped: Int?
    var rewatching: Int?
    var favorites: Int?
}

struct StatGenreCount: Codable, Hashable, Sendable {
    var genre: String?
    var count: Int?
}

struct StatVoiceCount: Codable, Hashable, Sendable {
    var voice: String?
    var count: Int?
}

struct ProfileStats: Codable, Hashable, Sendable {
    var total: Int?
    var movies: Int?
    var series: Int?
    var anime: Int?
    var rated: Int?
    var avg_score: Double?
    var episodes: Int?
    var hours_watched: Double?
    var top_genres: [StatGenreCount]?
    var score_hist: [String: Int]?
    var top_voices: [StatVoiceCount]?
}

struct ProfileListItem: Codable, Identifiable, Hashable, Sendable {
    var uid: String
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
    var tmdb_id: FlexString?
    var imdb_id: String?
    var aniliberty_alias: String?
    var episodes_total: FlexString?
    var local_id: String?
    var local_cat: String?
    var badge: String?
    var status: String?
    var score: Int?
    var episodes: Int?
    var favorite: Bool?
    var updated_at: String?

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: uid,
            id: id ?? uid,
            type: type ?? "movie",
            title: title,
            original_title: original_title,
            year: year,
            poster: poster,
            backdrop: backdrop,
            rating: rating,
            overview: overview,
            genres: genres,
            shiki_id: shiki_id,
            imdb_id: imdb_id,
            tmdb_id: tmdb_id,
            aniliberty_alias: aniliberty_alias,
            episodes_total: episodes_total,
            local_id: local_id,
            local_cat: local_cat,
            badge: badge,
            in_my_list: !(status ?? "").isEmpty || (score ?? 0) > 0
        )
    }
}

struct ProfileResponse: Codable, Sendable {
    var ok: Bool?
    var profile: ProfileInfo?
    var links: ProfileLinks?
    var counts: ProfileCounts?
    var stats: ProfileStats?
    var items: [ProfileListItem]?
    var collections: [UserCollection]?
    var achievements: [ProfileAchievement]? = nil
    var match_pct: Int?
    var read_only: Bool?
    var invited_count: Int? = nil
}

struct ProfileUpdateResponse: Codable, Sendable {
    var ok: Bool?
    var profile: ProfileInfo?
}

struct ListEntryState: Codable, Hashable, Sendable {
    var uid: String?
    var status: String?
    var score: Int?
    var episodes: Int?
    var favorite: Bool?
    var note: String? = nil
    var reaction: String? = nil
    var reaction_tags: [String]? = nil
}

struct ListItemEntryResponse: Codable, Sendable {
    var ok: Bool?
    var entry: ListEntryState?
    var shiki_linked: Bool?
}

struct WatchPartyParticipant: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var is_host: Bool? = nil
}

struct WatchPartyQueueItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var item: CatalogItem?
    var mode: String?
    var episode_num: Int?
    var playback: WatchPartyPlayback?
    var added_by: String?
}

struct SocialActivityItem: Codable, Identifiable, Sendable {
    var id: String { "\(user_id ?? "")|\(title ?? "")|\(ts ?? 0)" }
    var user_id: String?
    var username: String?
    var title: String?
    var status: String?
    var score: Int?
    var note: String?
    var ts: Double?
}

struct SocialActivityResponse: Codable, Sendable {
    var ok: Bool?
    var items: [SocialActivityItem]?
}

struct WatchPartyChatMessage: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var user_id: String?
    var name: String?
    var is_host: Bool?
    var text: String?
    var ts: Double?
}

struct WatchPartyPlayback: Codable, Hashable, Sendable {
    var ani_index: Int?
    var ani_quality: String?
    var hash: String?
    var file_id: Int?
    var title: String?
    var item_id: String?
    var embed_studio: String? = nil
    var embed_ep_id: Int? = nil
    var embed_index: Int? = nil
    var embed_url: String? = nil
}

struct WatchPartyState: Codable, Sendable {
    var ok: Bool?
    var code: String?
    var host_id: String? = nil
    var host_name: String? = nil
    var is_host: Bool?
    var can_control: Bool? = nil
    var mode: String?
    var episode_num: Int?
    var position_sec: Double?
    var paused: Bool?
    var revision: Int?
    var item: CatalogItem?
    var playback: WatchPartyPlayback?
    var participants: [WatchPartyParticipant]?
    var reactions: [PartyReaction]?
    var chat: [WatchPartyChatMessage]? = nil
    var queue: [WatchPartyQueueItem]? = nil
}

struct AppIosUpdateInfo: Codable, Sendable {
    var versionName: String?
    var build: Int?
    var size: Int?
    var downloadUrl: String?
    var changelog: String?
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
    var status: String
    var stage: String
    var progress: Double
    var resumePosSec: Double
    var durationSec: Double
    var needsSync: Bool
    var addedAt: TimeInterval
    var error: String
    var sourceUrl: String
    var torrentHash: String
    var torrentFileId: Int
    var itemId: String
    var quality: String
    var rx9070_4k: Bool? = nil
    var isAnime: Bool? = nil
}

struct PlayerLaunch: Identifiable, Hashable, Sendable {
    var id = UUID()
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
    var torrentFileName: String
    var torrentMeta: TorrentRelease?
    var transcodeQuality: String
    var nightMode: Bool = false
    var localPlayId: String
    var localMediaSourceId: String
    var localAudioStreamIndex: Int?
    var localAudioStreams: [JellyfinMediaStream]
    var localEpisodes: [JellyfinItem]
    var localEpIndex: Int
    var offlineId: String
    var offlineSubPath: String
    var offlineGroup: [OfflineDownloadItem]
    var offlineIndex: Int
    var embedStudio: String = ""
    var embedEpisodes: [EmbedEpisodeInfo] = []
    var embedIndex: Int = 0
    var embedDirectUrl: String = ""
    var embedAudioNames: [String] = []
    var embedExtSubtitles: [SubtitleTrackInfo] = []
    var embedPackSnapshot: EmbedPlayerPack? = nil
    var isOnlineGpu: Bool = false
    var isOnlineGpuWarming: Bool = false
    var gpuQuality: String = "fsrcnnx_4k"
    var isAnimeContent: Bool = false
    var initialSkipSegments: [SkipSegment] = []
    var tvChannel: LiveTvChannel? = nil
    var tvArchiveProg: LiveTvEpgProgram? = nil
    var isTvArchive: Bool = false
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

func pfHumanizeQuality(_ raw: String) -> String {
    switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "anime4k_4k": return "4K Anime4K"
    case "fsrcnnx_4k": return "4K Кино+"
    case "anime4k_1440p": return "2K Anime4K"
    case "fsrcnnx_1440p": return "2K Кино+"
    case "4k", "2160p": return "4K UHD"
    case "1440p", "2k": return "2K 1440p"
    case "1080p": return "Full HD 1080p"
    case "720p": return "HD 720p"
    case "480p": return "SD 480p"
    case "auto", "": return "Авто"
    default: return raw.uppercased()
    }
}

func pfHumanizeAiMode(_ mode: String) -> String {
    switch mode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "anime4k": return "Anime4K"
    case "kino": return "Кино+"
    case "off": return "Выкл"
    default: return "Авто"
    }
}

struct ExternalSubtitleItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var lang: String?
    var label: String?
    var url: String?
}

struct ExternalSubtitlesResponse: Codable, Sendable {
    var ok: Bool?
    var subtitles: [ExternalSubtitleItem]?
}

struct RemoteStateResponse: Codable, Sendable {
    var ok: Bool?
    var active: Bool?
    var title: String?
    var subtitle: String?
    var mode: String?
    var paused: Bool?
    var position_sec: Double?
    var duration_sec: Double?
    var volume: Double?
}

struct RemoteCommandItem: Codable, Hashable, Sendable {
    var id: String?
    var action: String
    var value: Double?
}

struct RemoteReportResponse: Codable, Sendable {
    var ok: Bool?
    var commands: [RemoteCommandItem]?
}

struct HeavyMediaItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var source: String?
    var arr_id: Int?
    var title: String?
    var year: Int?
    var size_gb: Double?
    var played: Bool?
}

struct HeavyMediaResponse: Codable, Sendable {
    var ok: Bool?
    var items: [HeavyMediaItem]?
}

struct ImportListResponse: Codable, Sendable {
    var ok: Bool?
    var format: String?
    var imported: Int?
    var watched_marked: Int?
}

struct CharacterRoleInfo: Codable, Hashable, Sendable {
    var character: String?
    var actor: String?
    var photo: String?
    var actor_photo: String?
    var role: String?
}

struct GalleryPayload: Codable, Sendable {
    var stills: [String]?
    var posters: [String]?
}

struct UserReactionInfo: Codable, Sendable {
    var reaction: String?
    var tags: [String]?
}

struct ReactResponse: Codable, Sendable {
    var ok: Bool?
    var reaction: String?
    var tags: [String]?
    var summary: [String: Int]?
}

struct TitleReviewItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var user_id: String?
    var username: String?
    var text: String?
    var score: Int?
    var spoiler: Bool?
    var ts: Double?
    var helpful_count: Int?
    var helpful_by_me: Bool?
    var is_mine: Bool?
}

struct TitleReviewsResponse: Codable, Sendable {
    var ok: Bool?
    var uid: String?
    var items: [TitleReviewItem]?
}

struct SearchTrendingPerson: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String?
    var role: String?
    var photo: String?
}

struct SearchTrendingResponse: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
    var people: [SearchTrendingPerson]?
}

struct ProfileAchievement: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String?
    var desc: String?
    var unlocked: Bool?
    var progress: Int?
    var target: Int?
}

struct SmartRouletteResponse: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
    var total_pool: Int?
}

struct SwipeSessionResponse: Codable, Sendable {
    var ok: Bool?
    var code: String?
    var pool: [CatalogItem]?
    var matches: [CatalogItem]?
    var participants: [String]?
}

struct LiveTvProgram: Codable, Hashable, Sendable {
    var id: String?
    var title: String?
    var description: String?
    var thumb: String?
    var start: String?
    var stop: String?
    var start_ts: Int64?
    var stop_ts: Int64?
    var duration: Int?
    var progress: Double?
    var remain_min: Int?
}

struct LiveTvNextProgram: Codable, Hashable, Sendable {
    var id: String?
    var title: String?
    var start: String?
    var stop: String?
    var start_ts: Int64?
    var in_min: Int?
}

struct LiveTvChannel: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var cid: String?
    var number: String?
    var name: String
    var description: String?
    var logo: String?
    var group: String?
    var url: String?
    var proxy_url: String?
    var dvr: Bool?
    var is_favorite: Bool?
    var program_now: LiveTvProgram?
    var program_next: LiveTvNextProgram?
}

struct LiveTvEpgProgram: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var description: String?
    var thumb: String?
    var start: String
    var stop: String
    var start_ts: Int64
    var stop_ts: Int64
    var duration: Int
    var is_live: Bool?
    var is_past: Bool?
    var has_archive: Bool?
    var progress: Double?
    var archive_url: String?
}

struct LiveTvEpgDay: Codable, Identifiable, Hashable, Sendable {
    var id: String { date_key }
    var date_key: String
    var weekday: String
    var date_label: String
    var is_today: Bool?
    var programs: [LiveTvEpgProgram]
}

struct LiveTvEpgResponse: Codable, Sendable {
    var ok: Bool?
    var error: String?
    var channel: LiveTvChannel?
    var program_now: LiveTvProgram?
    var program_next: LiveTvNextProgram?
    var days: [LiveTvEpgDay]?
    var server_ts: Int64?
}

struct LiveTvChannelsResponse: Codable, Sendable {
    var ok: Bool?
    var channels: [LiveTvChannel]?
    var groups: [String]?
    var custom_m3u: String?
    var custom_epg: String?
}

struct CuratedCollection: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var subtitle: String?
    var icon: String?
    var cat: String?
    var items: [CatalogItem]?

    var resolvedCategory: String {
        if let c = cat?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty {
            return c
        }
        if id.hasPrefix("cartoons_") || id == "ru_cartoons" { return "kids" }
        if id.hasPrefix("holiday_") || ["ghibli", "a1_hits", "mappa_hits", "short_anime", "theme_cozy_ghibli", "theme_winter_cozy"].contains(id) { return "anime_hol" }
        if ["theme_cyberpunk_noir", "theme_one_room", "theme_dark_academia", "theme_road_movie"].contains(id) { return "mood" }
        if id == "top_series" || id == "ru_series" { return "series" }
        return "top"
    }

    var supportsDeepCatalog: Bool {
        id.hasPrefix("theme_") || id.hasPrefix("cartoons_") || id.hasPrefix("ru_") || id.hasPrefix("holiday_")
    }
}

struct CuratedCollectionsResponse: Codable, Sendable {
    var ok: Bool?
    var error: String?
    var collections: [CuratedCollection]?
}

struct ConciergePick: Identifiable, Hashable, Sendable {
    var id: String { item.stableUid }
    var item: CatalogItem
    var matchPercent: Int
    var reason: String
}

func pfExtractSeasonNumber(explicitSeason: Int?, name: String?) -> Int {
    if let s = explicitSeason, s > 0 { return s }
    if let raw = name, !raw.isEmpty {
        if let r = raw.range(of: "(?:Сезон|Season|S)\\s*0*(\\d{1,3})", options: [.regularExpression, .caseInsensitive]) {
            let digits = String(raw[r]).filter(\.isNumber)
            if let n = Int(digits), n > 0 { return n }
        }
    }
    return 1
}

func pfCleanSeasonEpisodeTitle(_ raw: String?, ordinal: Int, multiSeason: Bool) -> String {
    var s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return "Серия \(ordinal)" }
    if multiSeason {
        s = s.replacingOccurrences(
            of: "^(?:Сезон|Season)\\s*\\d+\\s*[·•:\\-–—]\\s*",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return s.isEmpty ? "Серия \(ordinal)" : s
}

func pfSortEmbedEpisodesAscending(_ episodes: [EmbedEpisodeInfo]) -> [EmbedEpisodeInfo] {
    episodes.enumerated().sorted { a, b in
        let sa = pfExtractSeasonNumber(explicitSeason: a.element.season, name: a.element.name)
        let sb = pfExtractSeasonNumber(explicitSeason: b.element.season, name: b.element.name)
        if sa != sb { return sa < sb }
        let oa = a.element.ordinal ?? (a.offset + 1)
        let ob = b.element.ordinal ?? (b.offset + 1)
        if oa != ob { return oa < ob }
        return a.offset < b.offset
    }.map(\.element)
}

func pfSortLocalEpisodesAscending(_ episodes: [JellyfinItem]) -> [JellyfinItem] {
    episodes.enumerated().sorted { a, b in
        let sa = pfExtractSeasonNumber(explicitSeason: a.element.ParentIndexNumber, name: a.element.Name)
        let sb = pfExtractSeasonNumber(explicitSeason: b.element.ParentIndexNumber, name: b.element.Name)
        if sa != sb { return sa < sb }
        let oa = a.element.IndexNumber ?? (a.offset + 1)
        let ob = b.element.IndexNumber ?? (b.offset + 1)
        if oa != ob { return oa < ob }
        return a.offset < b.offset
    }.map(\.element)
}

func pfSortTorrentFilesAscending(_ files: [TorrentFileEntry]) -> [TorrentFileEntry] {
    files.enumerated().sorted { a, b in
        let sa = pfExtractSeasonNumber(explicitSeason: a.element.season, name: a.element.name)
        let sb = pfExtractSeasonNumber(explicitSeason: b.element.season, name: b.element.name)
        if sa != sb { return sa < sb }
        let oa = a.element.episode ?? Int.max
        let ob = b.element.episode ?? Int.max
        if oa != ob { return oa < ob }
        return a.offset < b.offset
    }.map(\.element)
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

// MARK: - PanderFlix 3.0 Cinema Pack Models

func pfStripEmojis(_ raw: String) -> String {
    let filtered = raw.unicodeScalars.filter { sc in
        if sc.value == 0xFE0F || sc.value == 0xFE0E || sc.value == 0x200D { return false }
        if sc.properties.isEmojiPresentation { return false }
        if sc.properties.generalCategory == .otherSymbol && sc.value >= 0x2600 { return false }
        return true
    }
    let str = String(String.UnicodeScalarView(filtered))
    return str
        .replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func pfSfSymbol(for iconKey: String?, fallback: String = "sparkles") -> String {
    switch (iconKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "flame", "fire", "hot", "trending": return "flame.fill"
    case "bolt", "zap", "fast", "4k", "gpu": return "bolt.fill"
    case "star", "rating", "top": return "star.fill"
    case "trophy", "award", "oscar": return "trophy.fill"
    case "crown", "king", "best": return "crown.fill"
    case "film", "movie", "cinema": return "film.fill"
    case "tv", "series", "live": return "tv.fill"
    case "heart", "love", "romance": return "heart.fill"
    case "clock", "time", "recap", "evening": return "clock.fill"
    case "shield", "kids", "safe": return "checkmark.shield.fill"
    case "book", "journal", "article": return "book.closed.fill"
    case "headphones", "audio", "voice": return "headphones"
    case "bell", "alert": return "bell.fill"
    case "eye", "watch": return "eye.fill"
    case "sparkles", "magic", "ai", "vibe": return "sparkles"
    case "diamond", "gem", "cult": return "suit.diamond.fill"
    case "check", "seal", "verified": return "checkmark.seal.fill"
    default: return fallback
    }
}

func pfToneColor(for tone: String?) -> Color {
    switch (tone ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "emerald", "green", "success": return Color(hexString: "#34D399")
    case "violet", "purple", "anime": return Color(hexString: "#A855F7")
    case "amber", "gold", "yellow", "orange": return Color(hexString: "#FBBF24")
    case "rose", "red", "pink", "hot": return Color(hexString: "#FB7185")
    case "cyan", "sky", "teal": return Color(hexString: "#22D3EE")
    default: return Color(hexString: "#38BDF8")
    }
}

struct TitleInsightBadge: Codable, Identifiable, Hashable, Sendable {
    var icon: String?
    var tone: String?
    var label: String

    var id: String { "\(icon ?? "")_\(tone ?? "")_\(label)" }

    init(icon: String? = nil, tone: String? = nil, label: String) {
        self.icon = icon
        self.tone = tone
        self.label = pfStripEmojis(label)
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let raw = try? single.decode(String.self) {
            self.icon = nil
            self.tone = nil
            self.label = pfStripEmojis(raw)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.icon = try c.decodeIfPresent(String.self, forKey: .icon)
        self.tone = try c.decodeIfPresent(String.self, forKey: .tone)
        let rawLabel = (try? c.decodeIfPresent(String.self, forKey: .label))
            ?? (try? c.decodeIfPresent(String.self, forKey: .text))
            ?? ""
        self.label = pfStripEmojis(rawLabel)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(icon, forKey: .icon)
        try c.encodeIfPresent(tone, forKey: .tone)
        try c.encode(label, forKey: .label)
    }

    enum CodingKeys: String, CodingKey {
        case icon, tone, label, text
    }
}

struct JournalArticleSection: Codable, Identifiable, Hashable, Sendable {
    var heading: String?
    var body: String?

    var id: String { "\(heading ?? "")_\((body ?? "").prefix(24))" }

    enum CodingKeys: String, CodingKey {
        case heading, body
    }
}

struct JournalArticleDetail: Codable, Identifiable, Hashable, Sendable {
    var slug: String?
    var title: String?
    var tag: String?
    var category: String?
    var read_min: Int?
    var date: String?
    var lead: String?
    var cover_url: String?
    var sections: [JournalArticleSection]?
    var items: [CatalogItem]?

    var id: String { slug ?? title ?? "article" }

    enum CodingKeys: String, CodingKey {
        case slug, title, tag, category, read_min, date, lead, cover_url, sections, items
    }
}

struct JournalArticleResponse: Codable, Sendable {
    var ok: Bool?
    var article: JournalArticleDetail?
}

struct FlowReelItem: Codable, Identifiable, Hashable, Sendable {
    var uid: String?
    var title: String?
    var original_title: String?
    var type: String?
    var year: FlexString?
    var rating: FlexString?
    var genres: [String]?
    var overview: String?
    var poster: String?
    var backdrop: String?
    var shiki_id: FlexString?
    var tmdb_id: FlexString?
    var imdb_id: String?
    var aniliberty_alias: String?
    var reasons: [String]?
    var badge_hook: String?

    var id: String { stableUid }

    var stableUid: String {
        if let u = uid, !u.isEmpty { return u }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    var displayTitle: String {
        let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let o = (original_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return o.isEmpty ? "Без названия" : o
    }

    var yearText: String { year?.value ?? "" }

    var numericRating: Double {
        let raw = (rating?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(raw.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }

    var ratingText: String {
        let n = numericRating
        if n > 0 { return String(format: "%.1f", n) }
        return (rating?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var typeDisplay: String {
        switch type {
        case "anime": return "Аниме"
        case "series": return "Сериал"
        default: return "Фильм"
        }
    }

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: stableUid,
            id: stableUid,
            type: type ?? "movie",
            title: title,
            original_title: original_title,
            year: year,
            poster: poster,
            backdrop: backdrop,
            rating: rating,
            overview: overview,
            genres: genres,
            shiki_id: shiki_id,
            imdb_id: imdb_id,
            tmdb_id: tmdb_id,
            aniliberty_alias: aniliberty_alias,
            reason: badge_hook
        )
    }

    enum CodingKeys: String, CodingKey {
        case uid, title, original_title, type, year, rating, genres, overview
        case poster, backdrop, shiki_id, tmdb_id, imdb_id, aniliberty_alias
        case reasons, badge_hook
    }
}

struct FlowFeedResponse: Codable, Sendable {
    var ok: Bool?
    var items: [FlowReelItem]?
}

struct VibeSearchResponse: Codable, Sendable {
    var ok: Bool?
    var query: String?
    var matched_themes: [String]?
    var items: [CatalogItem]?
}

struct TitleInsightArticle: Codable, Identifiable, Hashable, Sendable {
    var slug: String?
    var url: String?
    var title: String?
    var tag: String?

    var id: String {
        if let s = slug, !s.isEmpty { return s }
        if let u = url, !u.isEmpty { return u }
        return title ?? "article"
    }

    enum CodingKeys: String, CodingKey {
        case slug, url, title, tag
    }
}

struct TitleInsightCollection: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String?
    var count: Int?
}

struct TitleSoundtrackItem: Codable, Identifiable, Hashable, Sendable {
    var title: String?
    var query: String?
    var url: String?

    var id: String { "\(title ?? "")_\(url ?? query ?? "")" }

    enum CodingKeys: String, CodingKey {
        case title, query, url
    }
}

struct TitleInsightsResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var reasons: [String]?
    var badges: [TitleInsightBadge]?
    var articles: [TitleInsightArticle]?
    var collections: [TitleInsightCollection]?
    var awards: [String]? = nil
    var soundtrack: [TitleSoundtrackItem]? = nil
    var filler_episodes: [Int]? = nil
}

struct RecapBullet: Codable, Identifiable, Hashable, Sendable {
    var ep: Int?
    var name: String?
    var summary: String?

    var id: String { "\(ep ?? 0)_\(name ?? "")_\(summary ?? "")" }

    enum CodingKeys: String, CodingKey {
        case ep, name, summary
    }
}

struct RecapResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var title: String?
    var season: Int?
    var episode: Int?
    var spoiler_safe_upto: Int?
    var intro: String?
    var bullets: [RecapBullet]?
    var note: String?
}

struct RemoteSessionDevice: Codable, Identifiable, Hashable, Sendable {
    var device: String?
    var title: String?
    var live: Bool?
    var age_sec: Int?

    var id: String { "\(device ?? "dev")_\(title ?? "")" }

    enum CodingKeys: String, CodingKey {
        case device, title, live, age_sec
    }
}

struct RemoteSessionsResponse: Codable, Sendable {
    var ok: Bool?
    var sessions: [RemoteSessionDevice]?
    var handoff: HandoffEntry?
}

// MARK: - PanderFlix 3.5 Global Pack Models

struct FilmOfTheDayResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var date: String?
    var laurel: String?
    var awards: [String]?
    var item: CatalogItem?
}

struct GroupMatchResponse: Codable, Hashable, Sendable {
    var ok: Bool?
    var code: String?
    var type: String?
    var participants: [String]?
    var deck: [CatalogItem]?
    var my_votes: [String: Bool]?
    var matches: [CatalogItem]?
}

struct ProfileTop4Response: Codable, Sendable {
    var ok: Bool?
    var items: [CatalogItem]?
}

struct DiaryEntry: Codable, Identifiable, Hashable, Sendable {
    var uid: String?
    var title: String?
    var poster: String?
    var year: FlexString?
    var type: String?
    var status: String?
    var score: Int?
    var note: String?
    var ts: Double?
    var date: String?

    var id: String { "\(uid ?? "")_\(Int(ts ?? 0))_\(date ?? "")" }

    var stableUid: String {
        if let u = uid, !u.isEmpty { return u }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: stableUid,
            id: stableUid,
            type: type ?? "movie",
            title: title,
            year: year,
            poster: poster,
            user_status: status,
            user_score: score
        )
    }

    enum CodingKeys: String, CodingKey {
        case uid, title, poster, year, type, status, score, note, ts, date
    }
}

struct ProfileDiaryResponse: Codable, Sendable {
    var ok: Bool?
    var entries: [DiaryEntry]?
}

struct SavedMomentItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var uid: String?
    var title: String?
    var poster: String?
    var backdrop: String?
    var type: String?
    var episode_num: Int?
    var position_sec: Double?
    var note: String?
    var quote: String?
    var created_at: Double?

    var stableUid: String {
        if let u = uid, !u.isEmpty { return u }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: stableUid,
            id: stableUid,
            type: type ?? "movie",
            title: title,
            poster: poster,
            backdrop: backdrop
        )
    }
}

struct SavedMomentsResponse: Codable, Sendable {
    var ok: Bool?
    var moments: [SavedMomentItem]?
}

// MARK: - InSight AI 2.0 (Live Frame Actor/Anime Recognition + OP/ED & Shazam Music)

struct InSightCastPerson: Codable, Identifiable, Hashable, Sendable {
    var name: String
    var character: String?
    var photo: String?
    var is_guest: Bool?
    var kind: String?
    var confidence: Int?
    var char_id: String? = nil

    var id: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let c = (character ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cid = (char_id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(n)|\(c)|\(cid)"
    }

    func toJsonDict() -> [String: Any] {
        var d: [String: Any] = ["name": name]
        if let ch = character, !ch.isEmpty { d["character"] = ch }
        if let ph = photo, !ph.isEmpty { d["photo"] = ph }
        if let g = is_guest { d["is_guest"] = g }
        if let k = kind, !k.isEmpty { d["kind"] = k }
        if let cid = char_id, !cid.isEmpty { d["char_id"] = cid }
        return d
    }

    enum CodingKeys: String, CodingKey {
        case name, character, photo, is_guest, kind, confidence, char_id
    }
}

struct InSightTrack: Codable, Hashable, Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var cover: String?
    var label: String?
    var source: String?
    var yandex_url: String?
}

struct InSightThemes: Codable, Hashable, Sendable {
    var openings: [InSightTrack]?
    var endings: [InSightTrack]?

    enum CodingKeys: String, CodingKey {
        case openings, endings
    }

    init(openings: [InSightTrack]? = nil, endings: [InSightTrack]? = nil) {
        self.openings = openings
        self.endings = endings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let ops = try? c.decodeIfPresent([InSightTrack].self, forKey: .openings) {
            self.openings = ops
        } else if let strOps = try? c.decodeIfPresent([String].self, forKey: .openings) {
            self.openings = strOps.map { InSightTrack(title: $0) }
        } else {
            self.openings = nil
        }
        if let eds = try? c.decodeIfPresent([InSightTrack].self, forKey: .endings) {
            self.endings = eds
        } else if let strEds = try? c.decodeIfPresent([String].self, forKey: .endings) {
            self.endings = strEds.map { InSightTrack(title: $0) }
        } else {
            self.endings = nil
        }
    }
}

struct InSightMetaResponse: Codable, Sendable {
    var ok: Bool?
    var vision_online: Bool?
    var cast: [InSightCastPerson]?
    var themes: InSightThemes?

    enum CodingKeys: String, CodingKey {
        case ok, vision_online, cast, themes
    }

    init(ok: Bool? = true, vision_online: Bool? = nil, cast: [InSightCastPerson]? = nil, themes: InSightThemes? = nil) {
        self.ok = ok
        self.vision_online = vision_online
        self.cast = cast
        self.themes = themes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = try? c.decodeIfPresent(Bool.self, forKey: .ok)
        self.vision_online = try? c.decodeIfPresent(Bool.self, forKey: .vision_online)
        self.cast = try? c.decodeIfPresent([InSightCastPerson].self, forKey: .cast)
        self.themes = try? c.decodeIfPresent(InSightThemes.self, forKey: .themes)
    }
}

struct InSightMusicResponse: Codable, Sendable {
    var ok: Bool?
    var found: Bool?
    var track: InSightTrack?
    var elapsed_ms: Int?
}

struct InSightFrameResponse: Codable, Sendable {
    var ok: Bool?
    var in_frame: [InSightCastPerson]?
    var cast: [InSightCastPerson]? = nil
    var engine: String?
    var elapsed_ms: Int?
}

// MARK: - PanderConnect Cross-Device Handoff (v3.1.0)

struct PanderConnectDevice: Codable, Identifiable, Hashable, Sendable {
    var device_id: String
    var device_name: String?
    var platform: String?
    var screen: String?
    var active_title: String?
    var username: String?
    var last_seen: Double?
    var is_self: Bool?
    var age_sec: Int?

    var id: String { device_id }

    var displayName: String {
        let trimmed = (device_name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return (platform ?? "Устройство").uppercased()
    }

    var platformSymbol: String {
        let p = (platform ?? "").lowercased()
        let n = (device_name ?? "").lowercased()
        if p.contains("tv") || n.contains("tv") || n.contains("тв") { return "tv.fill" }
        if p.contains("ipad") || n.contains("ipad") { return "ipad" }
        if p.contains("ios") || p.contains("iphone") || n.contains("iphone") { return "iphone" }
        if p.contains("android") { return "smartphone" }
        if p.contains("mac") || p.contains("win") || p.contains("desktop") { return "desktopcomputer" }
        return "globe"
    }
}

struct PanderConnectDevicesResponse: Codable, Sendable {
    var ok: Bool?
    var devices: [PanderConnectDevice]?
}

struct PanderConnectCommand: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var uid: String
    var title: String?
    var poster: String?
    var media_type: String?
    var season: Int?
    var episode: Int?
    var position_sec: Int?
    var audio_label: String?
    var sub_label: String?
    var sender_device: String?
    var ts: Double?
}

struct PanderConnectPollResponse: Codable, Sendable {
    var ok: Bool?
    var commands: [PanderConnectCommand]?
}

struct PanderConnectRegisterResponse: Codable, Sendable {
    var ok: Bool?
    var device_id: String?
    var online_count: Int?
}

// MARK: - Episode Comments with Timestamps & Spoiler Shield (v3.1.0)

struct EpisodeCommentItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var item_key: String?
    var season: Int?
    var episode: Int?
    var user_id: String?
    var username: String?
    var body: String?
    var spoiler: Bool?
    var timecode_sec: Int?
    var reactions: [String: Int]?
    var my_reactions: [String]?
    var created_ts: Double?
    var is_mine: Bool?
}

struct EpisodeCommentsResponse: Codable, Sendable {
    var ok: Bool?
    var comments: [EpisodeCommentItem]?
    var total: Int?
}

struct EpisodeCommentPostResponse: Codable, Sendable {
    var ok: Bool?
    var comment: EpisodeCommentItem?
    var error: String?
}

struct EpisodeCommentReactResponse: Codable, Sendable {
    var ok: Bool?
    var id: String?
    var reaction: String?
    var active: Bool?
    var reactions: [String: Int]?
}

// MARK: - Kino-Passport & Wrapped (v3.1.0)

struct WrappedGenreStat: Codable, Identifiable, Hashable, Sendable {
    var name: String
    var pct: Int

    var id: String { name }
}

struct WrappedBadgeItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var icon: String?
    var title: String?
    var desc: String?

    var sfSymbolName: String {
        switch (icon ?? "").lowercased() {
        case "crown": return "crown.fill"
        case "flame": return "flame.fill"
        case "film": return "film.fill"
        case "star": return "star.fill"
        case "sparkles": return "sparkles"
        case "bolt": return "bolt.fill"
        case "heart": return "heart.fill"
        case "tv": return "tv.fill"
        default: return "rosette"
        }
    }
}

struct WrappedFavoriteItem: Codable, Identifiable, Hashable, Sendable {
    var uid: String
    var title: String?
    var poster: String?
    var rating: Double?
    var year: FlexString?
    var type: String?

    var id: String { uid }
}

struct WrappedTopWorld: Codable, Hashable, Sendable {
    var label: String?
    var share_pct: Double?
}

struct WrappedTitleCard: Codable, Identifiable, Hashable, Sendable {
    var uid: String?
    var title: String?
    var poster: String?
    var year: FlexString?
    var rating: Double?
    var wait_days: Int?
    var type: String?

    var id: String {
        if let u = uid, !u.isEmpty { return u }
        return (title ?? "") + "_" + (year?.value ?? "")
    }
}

struct WrappedCriticProfile: Codable, Hashable, Sendable {
    var title: String?
    var desc: String?
    var avg_rating: Double?
    var rated_count: Int?
    var tens_count: Int?
    var dist: [String: Int]?
}

struct WrappedDecadeBucket: Codable, Identifiable, Hashable, Sendable {
    var decade: Int
    var label: String?
    var count: Int?

    var id: Int { decade }
}

struct WrappedFavoriteDecade: Codable, Hashable, Sendable {
    var label: String?
    var decade: Int?
    var share_pct: Double?
    var timeline: [WrappedDecadeBucket]?
}

struct WrappedTop250: Codable, Hashable, Sendable {
    var count: Int?
    var better_than_pct: Double?
    var highlight: WrappedTitleCard?
}

struct WrappedExplorer: Codable, Hashable, Sendable {
    var code: String?
    var serial: String?
    var division: String?
    var avatar_url: String?
}

struct UserWrappedResponse: Codable, Sendable {
    var ok: Bool?
    var user_id: String?
    var username: String?
    var passport_url: String?
    var year: Int?
    var archetype: String?
    var total_titles: Int?
    var completed: Int?
    var watching: Int?
    var planned: Int?
    var est_hours: Int?
    var episodes_total: Int?
    var active_days: Int?
    var avg_rating: Double?
    var top_genres: [WrappedGenreStat]?
    var type_counts: [String: Int]?
    var badges: [WrappedBadgeItem]?
    var favorite_items: [WrappedFavoriteItem]?
    var top_world: WrappedTopWorld?
    var kept_word: WrappedTitleCard?
    var critic: WrappedCriticProfile?
    var favorite_decade: WrappedFavoriteDecade?
    var hall_of_fame: [WrappedTitleCard]?
    var top250: WrappedTop250?
    var explorer: WrappedExplorer?
    var next_2027: [WrappedTitleCard]?
    var error: String?
}

// MARK: - AI-Киноконсьерж (v3.2.0)

struct ConciergeRecommendItem: Codable, Identifiable, Hashable, Sendable {
    var uid: String?
    var id: String?
    var title: String?
    var original_title: String?
    var poster: String?
    var backdrop: String?
    var rating: FlexString?
    var year: FlexString?
    var type: String?
    var genres: [String]?
    var reason: String?

    var stableId: String {
        if let u = uid, !u.isEmpty { return u }
        if let i = id, !i.isEmpty { return i }
        return "\(type ?? "movie"):\((title ?? "").lowercased())"
    }

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: uid ?? id,
            id: id ?? uid,
            type: type ?? "movie",
            title: title,
            original_title: original_title,
            year: year,
            poster: poster,
            backdrop: backdrop,
            rating: rating,
            genres: genres,
            reason: reason
        )
    }
}

struct ConciergeRecommendResponse: Codable, Sendable {
    var ok: Bool?
    var query: String?
    var understood: String?
    var excluded_count: Int?
    var items: [ConciergeRecommendItem]?
    var error: String?
}

// MARK: - Family Profiles Switcher (v3.3.0)

struct FamilyProfileItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var avatar_icon: String?
    var avatar_color: String?
    var is_kids: Bool?
    var age_limit: Int?
    var has_pin: Bool?
    var active: Bool?
    var is_main: Bool?

    var sfSymbolName: String {
        switch (avatar_icon ?? "person").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "crown": return "crown.fill"
        case "sparkles": return "sparkles"
        case "star": return "star.fill"
        case "film": return "film.fill"
        case "tv": return "tv.fill"
        case "shield": return "shield.fill"
        case "flame": return "flame.fill"
        default: return "person.fill"
        }
    }

    var resolvedColorHex: String {
        let raw = (avatar_color ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "#38bdf8" : raw
    }
}

struct FamilyProfilesResponse: Codable, Sendable {
    var ok: Bool?
    var active_profile_id: String?
    var profiles: [FamilyProfileItem]?
    var pin_required: Bool?
    var error: String?
}

// MARK: - Shared Watch Clubs ("Кино-клубы") (v3.3.0)

struct WatchClubMember: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String?

    var displayName: String {
        let clean = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Участник" : clean
    }
}

struct WatchClubTitle: Codable, Identifiable, Hashable, Sendable {
    var uid: String
    var title: String?
    var poster: String?
    var year: FlexString?
    var rating: FlexString?
    var type: String?
    var added_by: String?
    var votes: [String]?

    var id: String { uid }
    var votesCount: Int { votes?.count ?? 0 }

    var displayTitle: String {
        let clean = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? uid : clean
    }

    func toCatalogItem() -> CatalogItem {
        CatalogItem(
            uid: uid,
            id: uid,
            type: type ?? "movie",
            title: title,
            year: year,
            poster: poster,
            rating: rating
        )
    }
}

struct WatchClubItem: Codable, Identifiable, Hashable, Sendable {
    var code: String
    var name: String?
    var owner_id: String?
    var owner_name: String?
    var is_owner: Bool?
    var members: [WatchClubMember]?
    var items: [WatchClubTitle]?
    var updated_at: Double?

    var id: String { code }

    var displayName: String {
        let clean = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Кино-клуб" : clean
    }
}

struct WatchClubsResponse: Codable, Sendable {
    var ok: Bool?
    var code: String?
    var clubs: [WatchClubItem]?
    var error: String?
}
