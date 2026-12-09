import Foundation

enum Lang: String, CaseIterable, Identifiable {
    case uk, en
    var id: String { rawValue }
    var label: String { self == .uk ? "Українська" : "English" }
    var steamLanguage: String { self == .uk ? "ukrainian" : "english" }
    var locale: Locale { Locale(identifier: rawValue) }
    /// Default: Ukrainian if the system language is Ukrainian, otherwise English.
    static var systemDefault: Lang { Locale.preferredLanguages.first?.hasPrefix("uk") == true ? .uk : .en }
    var s: Strings { self == .uk ? .uk : .en }
}

struct Strings {
    let windowTitle: String
    let price, from, to, discountFrom, anyDiscount, region, genre, allGenres, releaseYear, resetFilters, language: String
    let sortPopular, sortDiscount, sortPriceAsc, sortPriceDesc, sortName: String
    let errorTitle, emptyTitle, emptyText, loadMore, searchPrompt: String
    let until, openInSteam, copyLink, openHelp, openHint, noVideo, soundOn, mute: String
    let genreNames: [Int: String]
    let updatedFmt: (_ time: String, _ shown: Int, _ scanned: Int, _ total: Int) -> String

    static let uk = Strings(
        windowTitle: "Deal Radar",
        price: "Ціна", from: "від", to: "до", discountFrom: "Знижка від", anyDiscount: "Будь-яка",
        region: "Регіон цін", genre: "Жанр", allGenres: "Усі жанри", releaseYear: "Рік випуску",
        resetFilters: "Скинути фільтри", language: "Мова",
        sortPopular: "Популярні", sortDiscount: "За знижкою", sortPriceAsc: "Дешевші", sortPriceDesc: "Дорожчі", sortName: "За назвою",
        errorTitle: "Не вдалося завантажити знижки", emptyTitle: "Нічого не знайдено",
        emptyText: "Спробуй послабити фільтри: ціну, знижку, жанр чи рік.",
        loadMore: "Завантажити ще", searchPrompt: "Пошук серед усіх знижок",
        until: "до", openInSteam: "Відкрити в Steam", copyLink: "Копіювати посилання", openHelp: "Відкрити сторінку в Steam", openHint: "Натисни, щоб відкрити в Steam", noVideo: "Для цієї гри немає відео", soundOn: "Увімкнути звук", mute: "Вимкнути звук",
        genreNames: [19: "Бойовик", 21: "Пригоди", 122: "Рольова гра", 9: "Стратегія", 599: "Симулятор", 492: "Інді",
                     597: "Казуальна", 699: "Перегони", 701: "Спорт", 1664: "Головоломка", 1667: "Жахи",
                     1774: "Стрілянка", 1695: "Відкритий світ", 1662: "Виживання", 1685: "Кооператив"],
        updatedFmt: { "Оновлено \($0) · показано \($1) · переглянуто \($2) з \($3)" })

    static let en = Strings(
        windowTitle: "Deal Radar",
        price: "Price", from: "from", to: "to", discountFrom: "Discount from", anyDiscount: "Any",
        region: "Price region", genre: "Genre", allGenres: "All genres", releaseYear: "Release year",
        resetFilters: "Reset filters", language: "Language",
        sortPopular: "Popular", sortDiscount: "By discount", sortPriceAsc: "Cheapest", sortPriceDesc: "Most expensive", sortName: "By name",
        errorTitle: "Could not load deals", emptyTitle: "Nothing found",
        emptyText: "Try loosening the filters: price, discount, genre or year.",
        loadMore: "Load more", searchPrompt: "Search all discounted games",
        until: "until", openInSteam: "Open in Steam", copyLink: "Copy link", openHelp: "Open the Steam store page", openHint: "Click to open in Steam", noVideo: "No video for this game", soundOn: "Turn sound on", mute: "Mute",
        genreNames: [19: "Action", 21: "Adventure", 122: "RPG", 9: "Strategy", 599: "Simulation", 492: "Indie",
                     597: "Casual", 699: "Racing", 701: "Sports", 1664: "Puzzle", 1667: "Horror",
                     1774: "Shooter", 1695: "Open World", 1662: "Survival", 1685: "Co-op"],
        updatedFmt: { "Updated \($0) · showing \($1) · scanned \($2) of \($3)" })
}
