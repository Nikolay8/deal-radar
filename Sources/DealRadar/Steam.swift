import Foundation

struct Deal: Identifiable, Hashable {
    let id: Int            // appid
    let name: String
    let discountPct: Int
    let finalText: String
    let originalText: String?
    let finalCents: Int
    let endDate: Date?
    let year: Int?
    let imageURL: URL
    let previewURL: URL?   // short store trailer ("microtrailer", mp4)
    let trailerURL: URL?   // full trailer (HLS), preferred for the info card
    let summary: String?
    let screenshotURLs: [URL]   // up to 4 extra screenshots (600x338 thumbnails)
    var storeURL: URL { URL(string: "https://store.steampowered.com/app/\(id)")! }
}

struct DealsPage { let deals: [Deal]; let total: Int; let nextStart: Int }

enum Steam {
    static let pageSize = 100

    static func get(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.setValue("DealRadar/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 { throw URLError(.badServerResponse) }
        return data
    }

    private static let dataRequest: [String: Any] = ["include_release": true, "include_assets": true, "include_trailers": true, "include_basic_info": true, "include_screenshots": true]

    private static func url(_ endpoint: String, _ input: [String: Any]) throws -> URL {
        let json = String(decoding: try JSONSerialization.data(withJSONObject: input), as: UTF8.self)
        var c = URLComponents(string: "https://api.steampowered.com/\(endpoint)")!
        c.queryItems = [URLQueryItem(name: "input_json", value: json)]
        return c.url!
    }

    /// A page of discounted games (by popularity) with a minimum discount and optional genre tag.
    static func discounted(country: String, language: String, minDiscount: Int, tagID: Int?, start: Int) async throws -> DealsPage {
        // Steam ignores price filters in this API, so the price is filtered in the app (see Model).
        let price: [String: Any] = ["only_discount": true, "min_discount_percent": max(minDiscount, 1)]
        var filters: [String: Any] = ["price_filters": price]
        if let tagID { filters["tagids_must_match"] = [["tagids": [tagID]]] }
        let input: [String: Any] = [
            "query": ["start": start, "count": pageSize, "sort": 12, "filters": filters, "type_filters": ["include_apps": true]],
            "context": ["language": language, "country_code": country],
            "data_request": dataRequest
        ]
        struct R: Decodable {
            struct M: Decodable { let total_matching_records: Int? }
            struct Idd: Decodable { let appid: Int }
            struct B: Decodable { let metadata: M?; let ids: [Idd]?; let store_items: [StoreItem]? }
            let response: B
        }
        let r = try JSONDecoder().decode(R.self, from: try await get(try url("IStoreQueryService/Query/v1", input))).response
        let byID = Dictionary((r.store_items ?? []).compactMap(dealFrom).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ordered = (r.ids ?? []).compactMap { byID[$0.appid] }   // keep the popularity order
        return DealsPage(deals: ordered, total: r.metadata?.total_matching_records ?? ordered.count,
                         nextStart: start + (r.ids?.count ?? 0))
    }

    /// Text search across ALL discounted games. The store search page does the matching (it returns appids),
    /// then the same store API as above supplies names, prices, images and trailers.
    static func search(term: String, country: String, language: String, tagID: Int?, start: Int) async throws -> DealsPage {
        let count = 50
        var c = URLComponents(string: "https://store.steampowered.com/search/results/")!
        var items = [URLQueryItem(name: "term", value: term), URLQueryItem(name: "specials", value: "1"),
                     URLQueryItem(name: "json", value: "1"), URLQueryItem(name: "infinite", value: "1"),
                     URLQueryItem(name: "start", value: String(start)), URLQueryItem(name: "count", value: String(count)),
                     URLQueryItem(name: "cc", value: country.lowercased()), URLQueryItem(name: "l", value: language)]
        if let tagID { items.append(URLQueryItem(name: "tags", value: String(tagID))) }
        c.queryItems = items
        struct S: Decodable { let results_html: String?; let total_count: Int? }
        let page = try JSONDecoder().decode(S.self, from: try await get(c.url!))
        let html = page.results_html ?? ""
        let rows = matches(in: html, pattern: #"data-ds-itemkey="([A-Za-z]+_\d+)""#)
        let appIDs = rows.compactMap { $0.hasPrefix("App_") ? Int($0.dropFirst(4)) : nil }
        let total = page.total_count ?? appIDs.count
        let next = start + rows.count
        guard !appIDs.isEmpty else { return DealsPage(deals: [], total: total, nextStart: next) }

        let input: [String: Any] = [
            "ids": appIDs.map { ["appid": $0] },
            "context": ["language": language, "country_code": country],
            "data_request": dataRequest
        ]
        struct R: Decodable { struct B: Decodable { let store_items: [StoreItem]? }; let response: B }
        let r = try JSONDecoder().decode(R.self, from: try await get(try url("IStoreBrowseService/GetItems/v1", input))).response
        let byID = Dictionary((r.store_items ?? []).compactMap(dealFrom).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return DealsPage(deals: appIDs.compactMap { byID[$0] }, total: total, nextStart: next)
    }

    private static func matches(in text: String, pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    // MARK: - Mapping a store item to a Deal

    struct StoreItem: Decodable {
        struct Opt: Decodable {
            struct D: Decodable { let discount_end_date: Int? }
            let final_price_in_cents: String?
            let formatted_final_price: String?
            let formatted_original_price: String?
            let discount_pct: Int?
            let active_discounts: [D]?
        }
        struct Rel: Decodable { let steam_release_date: Int?; let original_release_date: Int? }
        struct Micro: Decodable { let filename: String?; let type: String? }
        struct Adaptive: Decodable { let cdn_path: String?; let encoding: String? }
        struct Highlight: Decodable { let microtrailer: [Micro]?; let adaptive_trailers: [Adaptive]? }
        struct Basic: Decodable { let short_description: String? }
        struct Trailers: Decodable { let highlights: [Highlight]? }
        struct Shot: Decodable { let filename: String? }
        struct Shots: Decodable { let all_ages_screenshots: [Shot]? }
        struct Assets: Decodable { let asset_url_format: String?; let header: String? }
        let basic_info: Basic?; let trailers: Trailers?; let assets: Assets?; let screenshots: Shots?
        let appid: Int?; let name: String?; let best_purchase_option: Opt?; let release: Rel?
    }

    static func dealFrom(_ i: StoreItem) -> Deal? {
        guard let id = i.appid, let name = i.name, let o = i.best_purchase_option,
              let pct = o.discount_pct, pct > 0 else { return nil }
        let end = o.active_discounts?.compactMap(\.discount_end_date).min().map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let ts = [i.release?.original_release_date, i.release?.steam_release_date].compactMap { $0 }.first { $0 > 0 }
        let year = ts.map { Calendar(identifier: .gregorian).component(.year, from: Date(timeIntervalSince1970: TimeInterval($0))) }
        // Newer games have a hash in the image path, so take the URL from the assets data.
        var img = URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(id)/header.jpg")!
        if let a = i.assets, let fmt = a.asset_url_format, let h = a.header,
           let u = URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/" + fmt.replacingOccurrences(of: "${FILENAME}", with: h)) { img = u }
        let trailers = "https://video.akamai.steamstatic.com/store_trailers/"
        let microFile = i.trailers?.highlights?.compactMap { $0.microtrailer?.first { $0.type == "video/mp4" }?.filename }.first
        let hlsPath = i.trailers?.highlights?.compactMap { $0.adaptive_trailers?.first { $0.encoding == "hls_h264" }?.cdn_path }.first
        let shots: [URL] = (i.screenshots?.all_ages_screenshots ?? []).prefix(4).compactMap { sh in
            guard let f = sh.filename else { return nil }
            // "…/ss_<hash>.jpg?t=…" -> "…/ss_<hash>.600x338.jpg?t=…" (small thumbnail instead of the full-size image)
            let thumb = f.replacingOccurrences(of: ".jpg", with: ".600x338.jpg")
            return URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/" + thumb)
        }
        return Deal(id: id, name: name, discountPct: pct,
                    finalText: o.formatted_final_price ?? "—", originalText: o.formatted_original_price,
                    finalCents: Int(o.final_price_in_cents ?? "") ?? 0, endDate: end, year: year, imageURL: img,
                    previewURL: microFile.flatMap { URL(string: trailers + $0) },
                    trailerURL: hlsPath.flatMap { URL(string: trailers + $0) },
                    summary: i.basic_info?.short_description, screenshotURLs: shots)
    }
}
