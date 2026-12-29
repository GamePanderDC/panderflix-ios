import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

final class SpotlightIndexer: @unchecked Sendable {
    static let shared = SpotlightIndexer()
    static let domainIdentifier = "com.panderflix.app.titles"
    private static let idPrefix = "panderflix:title:"

    private init() {}

    func index(item: CatalogItem, reason: String = "") {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let uid = item.stableUid.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = item.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty, !title.isEmpty else { return }

        let searchable = makeSearchableItem(item: item, reason: reason)
        CSSearchableIndex.default().indexSearchableItems([searchable]) { _ in }
    }

    func indexBatch(_ items: [CatalogItem], limit: Int = 40) {
        guard CSSearchableIndex.isIndexingAvailable(), !items.isEmpty else { return }
        var seen = Set<String>()
        var batch: [CSSearchableItem] = []
        batch.reserveCapacity(min(limit, items.count))

        for item in items {
            let uid = item.stableUid.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = item.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !uid.isEmpty, !title.isEmpty, !seen.contains(uid) else { continue }
            seen.insert(uid)
            batch.append(makeSearchableItem(item: item, reason: ""))
            if batch.count >= limit { break }
        }
        guard !batch.isEmpty else { return }
        CSSearchableIndex.default().indexSearchableItems(batch) { _ in }
    }

    func remove(uid: String) {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let clean = uid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [Self.idPrefix + clean]) { _ in }
    }

    func uid(from userActivity: NSUserActivity) -> String? {
        guard userActivity.activityType == CSSearchableItemActionType,
              let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String else {
            return nil
        }
        if identifier.hasPrefix(Self.idPrefix) {
            let uid = String(identifier.dropFirst(Self.idPrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return uid.isEmpty ? nil : uid
        }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func makeSearchableItem(item: CatalogItem, reason: String) -> CSSearchableItem {
        let uid = item.stableUid
        let attr = CSSearchableItemAttributeSet(contentType: .content)
        attr.title = item.displayTitle

        var metaParts: [String] = []
        if !reason.isEmpty { metaParts.append(reason) }
        if !item.typeDisplay.isEmpty { metaParts.append(item.typeDisplay) }
        if !item.yearText.isEmpty { metaParts.append(item.yearText) }
        if !item.ratingText.isEmpty { metaParts.append("IMDb/KP \(item.ratingText)") }
        if let genres = item.genres, !genres.isEmpty {
            metaParts.append(genres.prefix(3).joined(separator: ", "))
        }
        let overviewSnippet = (item.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !overviewSnippet.isEmpty {
            metaParts.append(String(overviewSnippet.prefix(140)))
        }
        attr.contentDescription = metaParts.joined(separator: " · ")

        var kw: [String] = [item.displayTitle, item.typeDisplay, "PanderFlix"]
        if let orig = item.original_title?.trimmingCharacters(in: .whitespacesAndNewlines), !orig.isEmpty {
            kw.append(orig)
        }
        if !item.yearText.isEmpty {
            kw.append(item.yearText)
        }
        if let genres = item.genres {
            kw.append(contentsOf: genres.prefix(5))
        }
        attr.keywords = kw.filter { !$0.isEmpty }
        attr.relatedUniqueIdentifier = uid

        let searchable = CSSearchableItem(
            uniqueIdentifier: Self.idPrefix + uid,
            domainIdentifier: Self.domainIdentifier,
            attributeSet: attr
        )
        searchable.expirationDate = Date().addingTimeInterval(60 * 60 * 24 * 60)
        return searchable
    }
}
