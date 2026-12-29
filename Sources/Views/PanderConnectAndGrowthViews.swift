import SwiftUI
import UIKit

// MARK: - 1. PanderConnect Incoming Handoff Banner

struct PanderConnectIncomingBanner: View {
    let command: PanderConnectCommand
    let api: PanderFlixAPI
    let onOpen: () -> Void
    let onDismiss: () -> Void

    private var senderName: String {
        let s = (command.sender_device ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "Другое устройство" : s
    }

    private var titleText: String {
        let t = (command.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? command.uid : t
    }

    private var detailLine: String {
        var parts: [String] = []
        if let s = command.season, s > 0, let e = command.episode, e > 0 {
            parts.append("S\(s)E\(e)")
        } else if let e = command.episode, e > 0 {
            parts.append("Серия \(e)")
        }
        if let pos = command.position_sec, pos > 0 {
            parts.append(formatSecondsClock(Double(pos)))
        }
        if let aud = command.audio_label, !aud.isEmpty {
            parts.append(aud)
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        LiquidGlassCard(cornerRadius: 20) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(PfColors.accent.opacity(0.24))
                        .frame(width: 42, height: 42)
                    Image(systemName: "tv.and.hifispeaker.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(PfColors.accent)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(PfColors.accent.opacity(0.55), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Передано с \(senderName) · \(titleText)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if !detailLine.isEmpty {
                        Text(detailLine)
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Button(action: onOpen) {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("Открыть")
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(PfColors.accent.opacity(0.90)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 0.9))
                }
                .buttonStyle(.plain)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .shadow(color: .black.opacity(0.48), radius: 18, y: 8)
        .padding(.horizontal, 14)
    }
}

// MARK: - 2. Episode Comments with Timestamps & Spoiler Shield

struct EpisodeCommentsSection: View {
    @EnvironmentObject var vm: MainViewModel
    let item: CatalogItem
    let defaultEpisode: Int?

    @State private var draftBody: String = ""
    @State private var draftTimecode: String = ""
    @State private var draftSpoiler: Bool = false
    @State private var submitting: Bool = false
    @State private var revealedSpoilerIds: Set<String> = []

    private var comments: [EpisodeCommentItem] {
        vm.episodeCommentsItemKey == item.stableUid ? vm.episodeComments : []
    }

    private func parseTimecodeSeconds(_ raw: String) -> Int? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let parts = clean.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2 {
            let m = max(0, parts[0])
            let s = max(0, min(59, parts[1]))
            return m * 60 + s
        }
        if parts.count == 3 {
            let h = max(0, parts[0])
            let m = max(0, min(59, parts[1]))
            let s = max(0, min(59, parts[2]))
            return h * 3600 + m * 60 + s
        }
        if let direct = Int(clean), direct >= 0 {
            return direct
        }
        return nil
    }

    private func formatTimecodeChip(_ sec: Int) -> String {
        let clamped = max(0, sec)
        let h = clamped / 3600
        let m = (clamped % 3600) / 60
        let s = clamped % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private func formatRelativeTime(_ ts: Double?) -> String {
        guard let ts, ts > 1_000_000_000 else { return "" }
        let diff = max(0, Int(Date().timeIntervalSince1970 - ts))
        if diff < 60 { return "только что" }
        if diff < 3600 { return "\(diff / 60) мин назад" }
        if diff < 86400 { return "\(diff / 3600) ч назад" }
        return "\(diff / 86400) дн назад"
    }

    private func submitComment() {
        let trimmed = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            vm.showToast("Напишите минимум 2 символа")
            return
        }
        let tc = parseTimecodeSeconds(draftTimecode)
        let epNum = (item.type == "movie") ? 0 : (defaultEpisode ?? 0)
        let seasonNum = epNum > 0 ? 1 : 0
        submitting = true
        Task {
            let ok = await vm.postEpisodeComment(
                itemKey: item.stableUid,
                season: seasonNum,
                episode: epNum,
                body: trimmed,
                spoiler: draftSpoiler,
                timecodeSec: tc
            )
            submitting = false
            if ok {
                draftBody = ""
                draftTimecode = ""
                draftSpoiler = false
            }
        }
    }

    var body: some View {
        LiquidGlassCard(cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 12) {
                // Header
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(PfColors.accent)
                        .frame(width: 30, height: 30)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(PfColors.accent.opacity(0.55), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Обсуждение и таймкоды")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Нажмите на таймкод, чтобы перейти к моменту")
                            .font(.system(size: 11.5))
                            .foregroundStyle(PfColors.textSecondary)
                    }

                    Spacer()

                    Text("\(comments.count)")
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.8))
                }

                // Composer
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Поделитесь впечатлением или моментом…", text: $draftBody, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 0.8))

                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                            TextField("мм:сс", text: $draftTimecode)
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .keyboardType(.numbersAndPunctuation)
                                .frame(width: 56)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.8))

                        Button {
                            draftSpoiler.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: draftSpoiler ? "checkmark.shield.fill" : "eye.slash.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("Спойлер")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(draftSpoiler ? Color.orange.opacity(0.38) : Color.white.opacity(0.09))
                            )
                            .overlay(
                                Capsule().stroke(draftSpoiler ? Color.orange.opacity(0.80) : PfColors.glassBorder, lineWidth: 0.85)
                            )
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 4)

                        Button(action: submitComment) {
                            HStack(spacing: 5) {
                                if submitting {
                                    ProgressView().tint(.white).scaleEffect(0.75)
                                } else {
                                    Image(systemName: "paperplane.fill")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                Text("Отправить")
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(PfColors.accent.opacity(0.88)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 0.9))
                        }
                        .buttonStyle(.plain)
                        .disabled(submitting)
                    }
                }

                // Comments list
                if vm.episodeCommentsLoading && comments.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView().tint(PfColors.accent)
                        Spacer()
                    }
                    .padding(.vertical, 12)
                } else if comments.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "text.bubble")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(PfColors.textSecondary)
                        Text("Пока нет комментариев — оставьте первый таймкод!")
                            .font(.system(size: 12.5))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .padding(.vertical, 6)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(comments) { c in
                            commentRow(c)
                        }
                    }
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
        .task(id: item.stableUid) {
            vm.loadEpisodeComments(itemKey: item.stableUid)
        }
    }

    @ViewBuilder
    private func commentRow(_ c: EpisodeCommentItem) -> some View {
        let isHiddenSpoiler = (c.spoiler == true) && !revealedSpoilerIds.contains(c.id)
        let mySet = Set(c.my_reactions ?? [])
        let counts = c.reactions ?? [:]
        let relTime = formatRelativeTime(c.created_ts)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PfColors.accent)

                Text((c.username?.isEmpty == false ? c.username! : "Зритель"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let ep = c.episode, ep > 0 {
                    let epLbl = (c.season ?? 0) > 0 ? "S\(c.season!)E\(ep)" : "Эп. \(ep)"
                    Text(epLbl)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(PfColors.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PfColors.accent.opacity(0.18), in: Capsule())
                        .overlay(Capsule().stroke(PfColors.accent.opacity(0.45), lineWidth: 0.7))
                }

                if !relTime.isEmpty {
                    Text(relTime)
                        .font(.system(size: 11))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                if c.is_mine == true {
                    Button {
                        vm.deleteEpisodeComment(commentId: c.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#FCA5A5"))
                            .frame(width: 26, height: 26)
                            .background(Color.red.opacity(0.18), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            // Clickable mm:ss timecode chip
            if let tc = c.timecode_sec, tc >= 0 {
                Button {
                    vm.playItemAtTimecode(
                        item,
                        season: c.season,
                        episode: c.episode,
                        positionSec: Double(tc)
                    )
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(formatTimecodeChip(tc))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(PfColors.accent.opacity(0.28), in: Capsule())
                    .overlay(Capsule().stroke(PfColors.accent.opacity(0.75), lineWidth: 0.85))
                }
                .buttonStyle(.plain)
            }

            // Body with Blurred Spoiler Shield
            ZStack {
                Text(c.body ?? "")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .blur(radius: isHiddenSpoiler ? 7 : 0)
                    .opacity(isHiddenSpoiler ? 0.42 : 1.0)

                if isHiddenSpoiler {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            _ = revealedSpoilerIds.insert(c.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "eye.fill")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(.orange)
                            Text("Спойлер · нажмите, чтобы показать")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Color.orange.opacity(0.65), lineWidth: 0.9))
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isHiddenSpoiler)

            // SF Symbol Reaction Pills (like / fire / heart)
            HStack(spacing: 8) {
                reactionPill(
                    commentId: c.id,
                    key: "like",
                    symbol: mySet.contains("like") ? "hand.thumbsup.fill" : "hand.thumbsup",
                    count: counts["like"] ?? 0,
                    active: mySet.contains("like"),
                    tint: PfColors.accent
                )
                reactionPill(
                    commentId: c.id,
                    key: "fire",
                    symbol: mySet.contains("fire") ? "flame.fill" : "flame",
                    count: counts["fire"] ?? 0,
                    active: mySet.contains("fire"),
                    tint: Color.orange
                )
                reactionPill(
                    commentId: c.id,
                    key: "heart",
                    symbol: mySet.contains("heart") ? "heart.fill" : "heart",
                    count: counts["heart"] ?? 0,
                    active: mySet.contains("heart"),
                    tint: Color.pink
                )
                Spacer()
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 0.8))
    }

    @ViewBuilder
    private func reactionPill(commentId: String, key: String, symbol: String, count: Int, active: Bool, tint: Color) -> some View {
        Button {
            vm.reactEpisodeComment(commentId: commentId, reaction: key)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(active ? tint : .white.opacity(0.75))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(active ? tint.opacity(0.24) : Color.white.opacity(0.08))
            )
            .overlay(
                Capsule().stroke(active ? tint.opacity(0.72) : Color.white.opacity(0.15), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Kino-Passport & Wrapped Sheet in Profile

struct KinoPassportWrappedSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    private var passportShareUrl: URL? {
        if let raw = vm.wrappedData?.passport_url, !raw.isEmpty, let u = URL(string: raw) {
            return u
        }
        let uname = (vm.wrappedData?.username ?? vm.username).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uname.isEmpty, let enc = uname.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "https://kino.gamepander.ru/u/\(enc)")
    }

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if vm.wrappedLoading && vm.wrappedData == nil {
                            VStack(spacing: 12) {
                                ProgressView().tint(PfColors.accent).scaleEffect(1.2)
                                Text("Собираем ваш Кино-паспорт…")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 80)
                        } else if let err = vm.wrappedError, vm.wrappedData == nil {
                            LiquidGlassCard(cornerRadius: 20) {
                                VStack(spacing: 12) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 28))
                                        .foregroundStyle(.orange)
                                    Text(err)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .multilineTextAlignment(.center)
                                    GlassPillButton(title: "Повторить", icon: "arrow.clockwise", primary: true) {
                                        Task { await vm.loadUserWrapped(force: true) }
                                    }
                                }
                                .padding(20)
                                .frame(maxWidth: .infinity)
                            }
                        } else if let data = vm.wrappedData {
                            wrappedHeroCard(data)
                            wrappedMetricsGrid(data)
                            if let genres = data.top_genres, !genres.isEmpty {
                                wrappedGenresCard(genres)
                            }
                            if let badges = data.badges, !badges.isEmpty {
                                wrappedBadgesCard(badges)
                            }
                            if let favs = data.favorite_items, !favs.isEmpty {
                                wrappedFavoritesCard(favs)
                            }
                            wrappedShareCard(data)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .refreshable {
                    await vm.loadUserWrapped(force: true)
                }
            }
            .navigationTitle("Кино-паспорт и Итоги")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        Task { await vm.loadUserWrapped(force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .task {
            await vm.loadUserWrapped(force: false)
        }
    }

    @ViewBuilder
    private func wrappedHeroCard(_ data: UserWrappedResponse) -> some View {
        let year = data.year ?? Calendar.current.component(.year, from: Date())
        let uname = (data.username?.isEmpty == false ? data.username! : vm.username)
        let archetype = (data.archetype?.isEmpty == false ? data.archetype! : "Киноман 4K")

        LiquidGlassCard(cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                        Text("КИНО-ПАСПОРТ \(year)")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(0.8)
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(PfColors.accent.opacity(0.65), lineWidth: 0.9))

                    Spacer()

                    if !uname.isEmpty {
                        Text("@\(uname)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                }

                Text(archetype)
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(.white)

                HStack(spacing: 8) {
                    if let days = data.active_days, days > 0 {
                        BadgeText(text: "Активных дней: \(days)", color: Color(hexString: "#34D399"))
                    }
                    if let tc = data.type_counts {
                        let aCnt = tc["anime"] ?? 0
                        let mCnt = tc["movie"] ?? 0
                        let sCnt = tc["series"] ?? 0
                        if aCnt > 0 { BadgeText(text: "Аниме: \(aCnt)", color: PfColors.accent) }
                        if mCnt > 0 { BadgeText(text: "Фильмы: \(mCnt)", color: Color.purple) }
                        if sCnt > 0 { BadgeText(text: "Сериалы: \(sCnt)", color: Color.cyan) }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [PfColors.accent.opacity(0.24), Color.purple.opacity(0.14), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    @ViewBuilder
    private func wrappedMetricsGrid(_ data: UserWrappedResponse) -> some View {
        let cols = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10),
        ]
        LazyVGrid(columns: cols, spacing: 10) {
            metricTile(icon: "clock.fill", tint: PfColors.accent, value: "\(data.est_hours ?? 0) ч", label: "Времени в кино")
            metricTile(icon: "film.stack.fill", tint: Color.purple, value: "\(data.total_titles ?? 0)", label: "Всего тайтлов")
            metricTile(icon: "checkmark.circle.fill", tint: Color(hexString: "#34D399"), value: "\(data.completed ?? 0)", label: "Завершено")
            let avgTxt = (data.avg_rating ?? 0) > 0 ? String(format: "%.1f", data.avg_rating ?? 0) : "—"
            metricTile(icon: "star.fill", tint: Color.yellow, value: avgTxt, label: "Средняя оценка")
        }
    }

    @ViewBuilder
    private func metricTile(icon: String, tint: Color, value: String, label: String) -> some View {
        LiquidGlassCard(cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.20), in: Circle())
                    .overlay(Circle().stroke(tint.opacity(0.50), lineWidth: 0.9))

                Text(value)
                    .font(.system(size: 22, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PfColors.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func wrappedGenresCard(_ genres: [WrappedGenreStat]) -> some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(PfColors.accent)
                        .frame(width: 28, height: 28)
                        .background(PfColors.accent.opacity(0.20), in: Circle())
                    Text("Топ жанров")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(.white)
                }

                ForEach(genres) { g in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(g.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(g.pct)%")
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(PfColors.accent)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(height: 7)
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [PfColors.accent, Color.purple.opacity(0.85)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(8, geo.size.width * CGFloat(min(100, max(5, g.pct))) / 100.0), height: 7)
                            }
                        }
                        .frame(height: 7)
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func wrappedBadgesCard(_ badges: [WrappedBadgeItem]) -> some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "rosette")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.yellow)
                        .frame(width: 28, height: 28)
                        .background(Color.yellow.opacity(0.20), in: Circle())
                    Text("Значки и достижения")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(.white)
                }

                LazyVStack(spacing: 9) {
                    ForEach(badges) { b in
                        HStack(spacing: 12) {
                            Image(systemName: b.sfSymbolName)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(PfColors.accent)
                                .frame(width: 36, height: 36)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(PfColors.accent.opacity(0.55), lineWidth: 0.9)
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.title ?? b.id)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(.white)
                                if let d = b.desc, !d.isEmpty {
                                    Text(d)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.8))
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func wrappedFavoritesCard(_ items: [WrappedFavoriteItem]) -> some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.pink)
                        .frame(width: 28, height: 28)
                        .background(Color.pink.opacity(0.20), in: Circle())
                    Text("Главные тайтлы")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(.white)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items) { fav in
                            VStack(alignment: .leading, spacing: 5) {
                                FallbackAsyncImage(
                                    primaryUrl: vm.api.resolveImageUrl(fav.poster, width: 280),
                                    fallbackUrl: nil
                                )
                                .frame(width: 88, height: 128)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.8))

                                Text(fav.title ?? fav.uid)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .frame(width: 88, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func wrappedShareCard(_ data: UserWrappedResponse) -> some View {
        if let shareUrl = passportShareUrl {
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "link")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                            .frame(width: 28, height: 28)
                            .background(PfColors.accent.opacity(0.20), in: Circle())
                        Text("Публичная ссылка Кино-паспорта")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    Text(shareUrl.absoluteString)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)

                    HStack(spacing: 10) {
                        ShareLink(item: shareUrl) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Поделиться")
                                    .font(.system(size: 13.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(PfColors.accent.opacity(0.88)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        GlassPillButton(title: "Копировать", icon: "doc.on.doc") {
                            UIPasteboard.general.string = shareUrl.absoluteString
                            vm.showToast("Ссылка на Кино-паспорт скопирована")
                        }
                    }
                }
                .padding(16)
            }
        }
    }
}
