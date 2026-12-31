import SwiftUI
import Combine
import AVKit

enum Sort: CaseIterable {
    case popular, discount, priceAsc, priceDesc, name
    func title(_ s: Strings) -> String {
        switch self {
        case .popular: return s.sortPopular
        case .discount: return s.sortDiscount
        case .priceAsc: return s.sortPriceAsc
        case .priceDesc: return s.sortPriceDesc
        case .name: return s.sortName
        }
    }
}

let genreIDs = [19, 21, 122, 9, 599, 492, 597, 699, 701, 1664, 1667, 1774, 1695, 1662, 1685]

let regions: [(code: String, symbol: String)] = [
    ("UA", "₴"), ("PL", "zł"), ("US", "$"), ("GB", "£"), ("DE", "€"), ("FR", "€"), ("ES", "€"), ("IT", "€"),
    ("NL", "€"), ("PT", "€"), ("AT", "€"), ("BE", "€"), ("FI", "€"), ("IE", "€"), ("GR", "€"),
    ("CZ", "Kč"), ("HU", "Ft"), ("RO", "lei"), ("BG", "лв"), ("SE", "kr"), ("NO", "kr"), ("DK", "kr"), ("CH", "CHF"),
    ("TR", "₺"), ("KZ", "₸"), ("RU", "₽"), ("IL", "₪"), ("AE", "AED"), ("SA", "SR"),
    ("CA", "CA$"), ("MX", "MXN"), ("BR", "R$"), ("AR", "ARS"), ("CL", "CLP"), ("CO", "COL$"), ("PE", "S/."),
    ("JP", "¥"), ("CN", "¥"), ("KR", "₩"), ("IN", "₹"), ("ID", "Rp"), ("TH", "฿"), ("VN", "₫"), ("PH", "₱"),
    ("MY", "RM"), ("SG", "S$"), ("HK", "HK$"), ("TW", "NT$"), ("AU", "A$"), ("NZ", "NZ$"), ("ZA", "R"),
]

@MainActor
final class Model: ObservableObject {
    @AppStorage("country") var country = "UA"
    @AppStorage("lang") var lang: Lang = .systemDefault
    var s: Strings { lang.s }
    @Published var minPrice = ""
    @Published var maxPrice = ""
    @Published var minDiscount = 0
    @Published var genre = 0
    @Published var minYear = ""
    @Published var maxYear = ""
    @Published var query = ""
    @Published var deals: [Deal] = []
    @Published var total = 0
    @Published var loading = false
    @Published var error: String?
    @Published var updated: Date?
    private var next = 0
    private var generation = 0
    private(set) var loadedKey: String?   // the server query and filters the current list was built from

    var canLoadMore: Bool { next < total && !loading }
    var scanned: Int { next }
    var hasFilters: Bool { !minPrice.isEmpty || !maxPrice.isEmpty || minDiscount != 0 || genre != 0 || !minYear.isEmpty || !maxYear.isEmpty || !query.isEmpty }
    func resetFilters() { minPrice = ""; maxPrice = ""; minDiscount = 0; genre = 0; minYear = ""; maxYear = ""; query = "" }

    var queryKey: String { "\(minPrice)|\(maxPrice)|\(minDiscount)|\(country)|\(genre)|\(query)|\(lang.rawValue)|\(minYear)|\(maxYear)" }

    /// Starts the list over. Only for a new query: it empties the list, so the scroll position is lost.
    func reload() async { loadedKey = queryKey; next = 0; deals = []; await loadMore() }

    /// `.task` can run again for an unchanged query; that must not reset the list.
    func reloadIfChanged() async { if queryKey != loadedKey { await reload() } }

    /// Periodic update: re-reads the pages already loaded and swaps them in at once, so the list stays where it is.
    func refresh() async {
        guard !loading else { return }
        if deals.isEmpty { await reload(); return }
        generation += 1
        let gen = generation
        loading = true
        defer { if gen == generation { loading = false } }
        let target = next
        var fresh: [Deal] = [], seen = Set<Int>(), position = 0, count = total
        do {
            repeat {
                let page = try await fetch(start: position)
                guard gen == generation else { return }
                fresh += matching(page.deals).filter { seen.insert($0.id).inserted }
                position = page.nextStart; count = page.total
                if page.deals.isEmpty { break }
            } while position < target && position < count
            deals = fresh; next = position; total = count; updated = Date(); error = nil
        } catch {
            // keep showing the old list; the next timer tick tries again
        }
    }

    private func fetch(start: Int) async throws -> DealsPage {
        let tag = genre == 0 ? nil : genre
        let term = query.trimmingCharacters(in: .whitespaces)
        return term.isEmpty
            ? try await Steam.discounted(country: country, language: lang.steamLanguage, minDiscount: minDiscount, tagID: tag, start: start)
            : try await Steam.search(term: term, country: country, language: lang.steamLanguage, tagID: tag, start: start)
    }

    /// Price, year and discount are filtered here (see loadMore).
    private func matching(_ page: [Deal]) -> [Deal] {
        let lo = Int(minPrice).map { $0 * 100 }, hi = Int(maxPrice).map { $0 * 100 }
        let y0 = Int(minYear), y1 = Int(maxYear)
        return page.filter { d in d.discountPct >= minDiscount
            && (lo.map { d.finalCents >= $0 } ?? true) && (hi.map { d.finalCents <= $0 } ?? true)
            && (y0 == nil || (d.year ?? 0) >= y0!) && (y1 == nil || (d.year ?? 9999) <= y1!) }
    }

    /// Loads pages until ~100 games match the price/year range (or the page limit is hit).
    func loadMore() async {
        generation += 1
        let gen = generation
        loading = true; error = nil
        defer { if gen == generation { loading = false } }
        var found = 0, pages = 0
        var seen = Set(deals.map(\.id))   // pages can overlap when popularity shifts; List needs unique ids
        do {
            while found < Steam.pageSize, pages < 30, pages == 0 || next < total {
                let page = try await fetch(start: next)
                guard gen == generation else { return }
                let matches = matching(page.deals).filter { seen.insert($0.id).inserted }
                deals += matches; found += matches.count; pages += 1
                total = page.total; next = page.nextStart; updated = Date()
                if page.deals.isEmpty { break }
            }
        } catch {
            guard gen == generation else { return }
            loadedKey = nil
            self.error = error.localizedDescription
        }
    }
}

struct ContentView: View {
    @StateObject private var m = Model()
    @State private var sort: Sort = .popular
    private let timer = Timer.publish(every: 1800, on: .main, in: .common).autoconnect()
    private var symbol: String { regions.first { $0.code == m.country }?.symbol ?? "" }

    var shown: [Deal] {
        var d = m.deals
                switch sort {
        case .popular: break
        case .discount: d.sort { ($0.discountPct, $1.finalCents) > ($1.discountPct, $0.finalCents) }
        case .priceAsc: d.sort { $0.finalCents < $1.finalCents }
        case .priceDesc: d.sort { $0.finalCents > $1.finalCents }
        case .name: d.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
        return d
    }

    /// How many extra screenshots fit next to the cover: none in a normal window, 3-4 in full screen.
    private func shotCount(width: CGFloat) -> Int { max(0, min(4, Int((width - 850) / 186))) }

    var body: some View {
        GeometryReader { geo in content(geo) }
    }

    private func content(_ geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            filters.padding(10)
            Divider()
            if let e = m.error, m.deals.isEmpty {
                message("exclamationmark.triangle", m.s.errorTitle, e)
            } else if m.deals.isEmpty && !m.loading {
                message("tag", m.s.emptyTitle, m.s.emptyText)
            } else {
                List {
                    ForEach(shown) { deal in
                        DealRow(deal: deal, s: m.s, locale: m.lang.locale, shotCount: shotCount(width: geo.size.width))
                            .listRowSeparator(.visible)
                            .listRowSeparatorTint(Color.primary.opacity(0.15))
                            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    }
                    if m.canLoadMore {
                        Button(m.s.loadMore) { Task { await m.loadMore() } }
                            .frame(maxWidth: .infinity).buttonStyle(.link).padding(.vertical, 6)
                    }
                }.listStyle(.inset)
            }
            Divider()
            HStack {
                if m.loading { ProgressView().controlSize(.small) }
                Text(m.updated.map { m.s.updatedFmt($0.formatted(.dateTime.hour().minute().locale(m.lang.locale)), shown.count, m.scanned, m.total) } ?? "")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }.padding(.horizontal, 10).padding(.vertical, 6)
        }
        .navigationTitle("")
        .searchable(text: $m.query, prompt: m.s.searchPrompt)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                // Title and language menu are one group, so the menu sits right after the title.
                HStack(spacing: 14) {
                    Text(m.s.windowTitle).font(.headline)
                    Menu {
                        Picker(m.s.language, selection: $m.lang) {
                            ForEach(Lang.allCases) { Text($0.label).tag($0) }
                        }.pickerStyle(.inline)
                    } label: {
                        Text(m.lang.label)
                    }.help(m.s.language)
                }
            }
        }
        .onReceive(timer) { _ in Task { await m.refresh() } }
        // reload when filters change (with a short debounce)
        .task(id: m.queryKey) {
            if m.loadedKey != nil { try? await Task.sleep(nanoseconds: 600_000_000) }
            if !Task.isCancelled { await m.reloadIfChanged() }
        }
        .frame(minWidth: 880, minHeight: 520)
    }

    var filters: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(m.s.price).foregroundStyle(.secondary).fixedSize()
                TextField(m.s.from, text: $m.minPrice).frame(width: 64)
                Text("–")
                TextField(m.s.to, text: $m.maxPrice).frame(width: 64)
                Text(symbol).foregroundStyle(.secondary)
                Divider().frame(height: 18)
                Picker(m.s.discountFrom, selection: $m.minDiscount) {
                    ForEach([0, 25, 50, 75, 90], id: \.self) { Text($0 == 0 ? m.s.anyDiscount : "−\($0)%").tag($0) }
                }.frame(width: 190)
                Spacer()
                Picker(m.s.region, selection: $m.country) {
                    ForEach(regions, id: \.code) { r in
                        Text("\(m.lang.locale.localizedString(forRegionCode: r.code) ?? r.code) (\(r.symbol))").tag(r.code)
                    }
                }.frame(width: 260).help(m.s.region)
                Picker("", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.title(m.s)) } }
                    .labelsHidden().frame(width: 130)
            }
            HStack(spacing: 8) {
                Picker(m.s.genre, selection: $m.genre) {
                    Text(m.s.allGenres).tag(0)
                    ForEach(genreIDs, id: \.self) { Text(m.s.genreNames[$0] ?? "").tag($0) }
                }.frame(width: 230)
                Divider().frame(height: 18)
                Text(m.s.releaseYear).foregroundStyle(.secondary).fixedSize()
                TextField(m.s.from, text: $m.minYear).frame(width: 64)
                Text("–")
                TextField(m.s.to, text: $m.maxYear).frame(width: 64)
                Spacer()
                if m.hasFilters { Button(m.s.resetFilters) { m.resetFilters() } }
            }
        }.textFieldStyle(.roundedBorder)
    }

    func message(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 36)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DealRow: View {
    let deal: Deal
    let s: Strings
    let locale: Locale
    var shotCount = 0
    var body: some View {
        Button { NSWorkspace.shared.open(deal.storeURL) } label: {
            HStack(spacing: 12) {
                HoverPreview(deal: deal, s: s, locale: locale)
                if shotCount > 0 {
                    HStack(spacing: 8) {
                        ForEach(Array(deal.screenshotURLs.prefix(shotCount).enumerated()), id: \.offset) { _, url in
                            ShotThumb(url: url)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(deal.name).font(.title3.weight(.semibold)).lineLimit(3)
                    if let y = deal.year { Text(String(y)).font(.callout).foregroundStyle(.secondary) }
                    if let end = deal.endDate {
                        Text("\(s.until) \(end.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale)))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text("-\(deal.discountPct)%").font(.title3.bold()).foregroundStyle(.black)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color(red: 0.55, green: 0.76, blue: 0.1), in: RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .trailing) {
                    if let o = deal.originalText { Text(o).strikethrough().font(.caption).foregroundStyle(.secondary) }
                    Text(deal.finalText).font(.body.monospacedDigit())
                }.frame(minWidth: 100, alignment: .trailing)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(s.openHelp)
        .contextMenu {
            Button(s.openInSteam) { NSWorkspace.shared.open(deal.storeURL) }
            Button(s.copyLink) {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(deal.storeURL.absoluteString, forType: .string)
            }
        }
    }
}

/// Cover image; hovering it opens an info card (trailer, description, price) in a popover.
struct HoverPreview: View {
    let deal: Deal
    let s: Strings
    let locale: Locale
    @State private var hovering = false
    @State private var showCard = false

    var body: some View {
        ZStack {
            AsyncImage(url: deal.imageURL) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.gray.opacity(0.2) }
            Image(systemName: "play.circle.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(hovering ? 0.9 : 0))
                .shadow(radius: 4)
        }
        .frame(width: 276, height: 130).clipShape(RoundedRectangle(cornerRadius: 6))
        .onHover { hovering = $0 }
        .task(id: hovering) {
            if hovering {
                try? await Task.sleep(nanoseconds: 450_000_000)   // ignore quick fly-bys
                if !Task.isCancelled { showCard = true }
            } else { showCard = false }
        }
        .popover(isPresented: $showCard, arrowEdge: .leading) { InfoCard(deal: deal, s: s, locale: locale) }
    }
}

struct InfoCard: View {
    let deal: Deal
    let s: Strings
    let locale: Locale
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if let url = deal.trailerURL ?? deal.previewURL {
                    PreviewPlayerView(url: url, s: s)
                } else {
                    AsyncImage(url: deal.imageURL) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.gray.opacity(0.2) }
                        .overlay(alignment: .bottom) {
                            Text(s.noVideo).font(.caption).padding(4).frame(maxWidth: .infinity).background(.black.opacity(0.5)).foregroundStyle(.white)
                        }
                }
            }
            .frame(width: 448, height: 252).background(.black).clipShape(RoundedRectangle(cornerRadius: 8))

            Text(deal.name).font(.title3.weight(.semibold)).lineLimit(2)
            HStack(spacing: 8) {
                if let y = deal.year { Text(String(y)).foregroundStyle(.secondary) }
                if let end = deal.endDate {
                    Text("\(s.until) \(end.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale)))").foregroundStyle(.secondary)
                }
            }.font(.callout)
            if let t = deal.summary, !t.isEmpty {
                Text(t).font(.callout).foregroundStyle(.secondary).lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Text("-\(deal.discountPct)%").font(.title3.bold()).foregroundStyle(.black)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color(red: 0.55, green: 0.76, blue: 0.1), in: RoundedRectangle(cornerRadius: 4))
                if let o = deal.originalText { Text(o).strikethrough().foregroundStyle(.secondary) }
                Text(deal.finalText).font(.title3.monospacedDigit())
                Spacer()
            }
            Text(s.openHint).font(.caption).foregroundStyle(.tertiary)
        }
        .padding(14).frame(width: 476)
    }
}

/// Plays a trailer in a loop (sound on unless the user muted it). HLS and mp4 both work.
final class PreviewPlayer: ObservableObject {
    let player: AVPlayer
    private var observers: [AnyCancellable] = []
    @Published var ready = false

    init(url: URL) {
        player = AVPlayer(url: url)
        player.isMuted = UserDefaults.standard.bool(forKey: "trailerMuted")
        observers.append(player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.ready = ($0 == .playing) })
        observers.append(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: player.currentItem)
            .sink { [weak self] _ in self?.player.seek(to: .zero); self?.player.play() })
        player.play()
    }
    deinit { player.pause() }
}

struct PreviewPlayerView: View {
    let s: Strings
    @StateObject private var pp: PreviewPlayer
    @AppStorage("trailerMuted") private var muted = false
    init(url: URL, s: Strings) { self.s = s; _pp = StateObject(wrappedValue: PreviewPlayer(url: url)) }
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            PlayerSurface(player: pp.player).opacity(pp.ready ? 1 : 0)
            if !pp.ready { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
            Button { muted.toggle() } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 14)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(.black.opacity(0.55), in: Circle())
            }.buttonStyle(.plain).padding(10).help(muted ? s.soundOn : s.mute)
        }
        .animation(.easeIn(duration: 0.2), value: pp.ready)
        .onChange(of: muted) { pp.player.isMuted = $0 }
    }
}

struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        let l = AVPlayerLayer(player: player)
        l.videoGravity = .resizeAspectFill
        v.layer = l
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}

/// Small screenshot in the row; hovering it opens a popover with a ~3x larger copy.
struct ShotThumb: View {
    let url: URL
    @State private var hovering = false
    @State private var showBig = false

    var body: some View {
        AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.gray.opacity(0.2) }
            .frame(width: 178, height: 100).clipShape(RoundedRectangle(cornerRadius: 5))
            .onHover { hovering = $0 }
            .task(id: hovering) {
                if hovering {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if !Task.isCancelled { showBig = true }
                } else { showBig = false }
            }
            .popover(isPresented: $showBig, arrowEdge: .bottom) {
                // the 600x338 thumbnail is already loaded, so the larger view opens instantly
                AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fit) } placeholder: { ProgressView() }
                    .frame(width: 600, height: 338).background(.black)
            }
    }
}
