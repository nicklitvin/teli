import Foundation

/// What changed in each release, newest first. Shown in Settings; the first entry is the current version.
enum Version {
    struct Note: Identifiable {
        let version: String
        let date: String
        let items: [String]
        var id: String { version }
    }

    static let notes: [Note] = [
        Note(version: "1.26.1", date: "2027-01-01", items: [
            "Swipe down to close a title’s page: no more X in the corner",
        ]),
        Note(version: "1.26.0", date: "2026-12-31", items: [
            "Highlights now say what type of viewer you are",
        ]),
        Note(version: "1.25.1", date: "2026-12-31", items: [
            "A cleaner stats page, with your highlights as tiles",
            "A fresher look for the picture of your galaxy, without genre names over your stars",
        ]),
        Note(version: "1.24.1", date: "2026-12-31", items: [
            "The picture of your galaxy names the same genres as your map",
        ]),
        Note(version: "1.24.0", date: "2026-12-31", items: [
            "The picture of your galaxy is cleaner: your map without the glow, with a chart of your ratings and your highlights below it",
        ]),
        Note(version: "1.23.1", date: "2026-12-31", items: [
            "Your own stars stand out in the picture of your galaxy",
        ]),
        Note(version: "1.23.0", date: "2026-12-31", items: [
            "The top left of the map says what you’re looking at: For you, Discover, Watched or Saved",
            "Export your galaxy: a picture of everything you’ve rated, in Your stats",
            "Your stats show your highlights: favorite genre, best decade, least known favorite and more",
        ]),
        Note(version: "1.22.1", date: "2026-12-31", items: [
            "Ok has a neutral face 😐 instead of a smiling one",
        ]),
        Note(version: "1.22.0", date: "2026-12-31", items: [
            "Contact support in Settings: write your message and send it without leaving Teli",
        ]),
        Note(version: "1.21.1", date: "2026-12-27", items: [
            "Teli asks about notifications the first time you open it (iPhone)",
        ]),
        Note(version: "1.21.0", date: "2026-12-27", items: [
            "Auto-save keeps a backup file up to date in the Files app, under On My iPhone > Teli. Turn it off in Settings (iPhone)",
            "Teli notices a backup in that folder and offers to import it, by name (iPhone)",
        ]),
        Note(version: "1.20.0", date: "2026-12-27", items: [
            "A reminder to rate what you’ve watched, if you haven’t opened Teli in a week. At most one a week, and you can turn it off in Settings (iPhone)",
        ]),
        Note(version: "1.19.7", date: "2026-12-26", items: [
            "Titles on the map always show their name and poster",
        ]),
        Note(version: "1.19.6", date: "2026-12-26", items: [
            "See what’s new the first time you open Teli after an update, and hear when there’s a new version on the App Store",
            "In the EU, UK and Switzerland, Teli asks before showing ads, and Settings has Ad privacy choices",
        ]),
        Note(version: "1.19.5", date: "2026-12-25", items: [
            "Settings links to the privacy policy and support",
        ]),
        Note(version: "1.19.4", date: "2026-12-25", items: [
            "More room to type: the zoom button steps aside while you search",
        ]),
        Note(version: "1.19.3", date: "2026-12-25", items: [
            "Your stats is now the first row in Settings and opens a page of its own",
        ]),
        Note(version: "1.19.2", date: "2026-12-25", items: [
            "Settings: your stats have their own section, under your data",
            "Not interested matches the cards in the rest of Teli",
            "Remove ads goes straight to the payment screen (iPhone)",
        ]),
        Note(version: "1.19.1", date: "2026-12-25", items: [
            "Saved shows only your saved titles on the map, the way Watched does",
        ]),
        Note(version: "1.19.0", date: "2026-12-25", items: [
            "Remove ads for good with a one-time purchase: tap Remove ads on any ad, or find it in Settings (iPhone)",
            "Teli counts which buttons and filters get used, anonymously, to decide what to improve. Never what you search for, write, or which titles you rate",
        ]),
        Note(version: "1.18.0", date: "2026-12-25", items: [
            "A one-page guide to how Teli works, shown the first time you open it and kept in Settings",
            "Settings: simpler stats, covering everything you’ve rated",
            "Settings: earlier updates are folded away",
        ]),
        Note(version: "1.17.1", date: "2026-12-25", items: [
            "Names and posters sit higher in the filters, right under type",
            "Genres in the filters look like the decades, themes and creators",
            "No more tooltip when you tap the zoom button",
        ]),
        Note(version: "1.17.0", date: "2026-12-25", items: [
            "Now and then the row of cards has an ad: just swipe past it",
        ]),
        Note(version: "1.16.3", date: "2026-12-25", items: [
            "Tap a genre on the map and it is picked in your filters, with its titles in the same row of cards you swipe",
            "Slide on the zoom button any way to zoom, and double-tap it to see the whole map; a tap shows how",
        ]),
        Note(version: "1.16.2", date: "2026-12-24", items: [
            "One look for every filter: the tiles from Show me are now used for sorting, ratings, type, genres and the map",
        ]),
        Note(version: "1.16.1", date: "2026-12-24", items: [
            "The settings gear sits in the bottom row with the other buttons, in reach of your thumb",
        ]),
        Note(version: "1.16.0", date: "2026-12-24", items: [
            "What you have watched and saved now lives in the filters, next to For you and Discover",
            "Sort watched titles by recent, oldest or best, and filter them by rating",
            "A settings gear replaces Profile, with your stats and every setting in one place",
        ]),
        Note(version: "1.15.3", date: "2026-12-24", items: [
            "The zoom button is a magnifying glass: a plus to zoom in, a minus once you are all the way in",
        ]),
        Note(version: "1.15.2", date: "2026-12-24", items: [
            "Simpler filters: just For you, Discover and Watched. Fresh picks and Uncharted are gone; your picks still come in a new order each time you open the app",
        ]),
        Note(version: "1.15.1", date: "2026-12-24", items: [
            "New app icon: a TV with a galaxy ring around it",
        ]),
        Note(version: "1.15.0", date: "2026-12-24", items: [
            "Filters start with one choice: For you, Discover or Watched. Only one is on at a time, and everything below narrows it",
            "Each card shows which of the three you're looking at, and searching in Watched looks only through what you've rated",
        ]),
        Note(version: "1.14.0", date: "2026-12-24", items: [
            "New filters: a clean sheet with colorful genre tiles, rows you swipe, and a button that says how many titles match",
            "Cards you rate, save or hide stay in the row, so you can go back to them",
            "Not interested is on every card, movies and shows, in searches too",
        ]),
        Note(version: "1.13.0", date: "2026-12-24", items: [
            "No more tabs: the Galaxy fills the whole screen, and your profile is a button in the top right",
        ]),
        Note(version: "1.12.0", date: "2026-12-24", items: [
            "For You is part of the Galaxy now: swipe your picks and the map flies to each one",
            "Search, filters and zoom share one row at the bottom",
            "Filters hold everything else: type, genres, Discover, Uncharted and fresh picks. They narrow your picks and searches as well as the map",
        ]),
        Note(version: "1.11.0", date: "2026-12-23", items: [
            "Galaxy: search sits at the bottom, in thumb’s reach",
            "Swipe through search results and the map flies from one title to the next, or tap the arrows",
            "The Crew tab is gone",
        ]),
        Note(version: "1.10.0", date: "2026-11-30", items: [
            "For You leaves out your watchlist, and saving a card takes it out of the feed",
            "Switching Discover on or off starts the feed from the top",
            "Galaxy: a zoom control in the bottom right: tap + or −, or drag it up to zoom in and down to zoom out",
        ]),
        Note(version: "1.9.1", date: "2026-11-19", items: [
            "For You cards fit the screen: the poster, title and buttons no longer run off the sides",
        ]),
        Note(version: "1.9.0", date: "2026-11-19", items: [
            "Rate something as didn’t finish, alongside good, ok and bad",
            "Galaxy: highlighting genres, decades, themes or creators changes the map only, with no list card",
            "Galaxy: filter sections fold open and closed, and the panel says how many titles are shown",
            "Profile: a count of what you’ve watched, like the watchlist’s count of what’s to watch",
            "Profile: filters and search step aside while stats are open (stats always cover everything) and come back after",
            "Rating has no Cancel button: swipe it down to leave",
            "Map filters open at full height, with no Done button",
            "Posters beside names is now just Posters",
        ]),
        Note(version: "1.8.1", date: "2026-11-19", items: [
            "For You pages line up with the screen however far you scroll",
            "Uncharted and neighbourhood cards no longer crash when you’ve added titles by hand",
            "Galaxy always shows the map on first open",
        ]),
        Note(version: "1.8.0", date: "2026-11-18", items: [
            "Ratings get a short note (up to 100 characters) instead of keywords; keywords you’d picked carry over as the note",
            "For You is more varied: liking a few of a franchise no longer fills the feed with it",
            "Hide something and titles like it stay out of the next page of picks",
            "Galaxy: names hold still while you move the map and fade in once it settles",
            "Galaxy: posters beside names, an option in the filters",
            "Galaxy: titles sit in a neighbourhood of their own genre (IT is in Horror now)",
        ]),
        Note(version: "1.7.0", date: "2026-11-17", items: [
            "Galaxy: one neighbourhood per genre, so no more \"Comedy\" next to \"Comedy & Western\" or \"Crime\" next to \"Crime shows\"",
            "Galaxy: show what you’ve seen, what you haven’t, or both",
            "Galaxy: highlight several genres, decades, themes and creators at once",
            "Galaxy: taps only pick titles and neighbourhoods whose names are showing",
            "Galaxy: bubbles are gone; every title is a dot",
        ]),
        Note(version: "1.6.0", date: "2026-11-17", items: [
            "The iPhone app: everything from the web app, natively",
            "Galaxy: neighbourhoods with the same name are one place now, with easier-to-read names",
            "Galaxy: hide all names, or show neighbourhoods as bubbles so only what you watched stands out",
            "Settings has your rating keywords: rename, remove or add up to 16",
            "Reset everything asks first",
            "Search has a back-to-top button once you scroll down",
            "Watch together is marked as under construction",
        ]),
        Note(version: "1.5.1", date: "2026-11-15", items: [
            "Posters load reliably: right-sized thumbnails, and a failed one tries again",
            "Real posters for about 7,700 shows, from TVmaze",
        ]),
        Note(version: "1.5.0", date: "2026-11-10", items: [
            "Galaxy is a map of the whole library, with your ratings as constellations",
            "About 30,500 titles, including 22,000 films",
            "Watchlist stats: how much you save and go on to watch",
        ]),
        Note(version: "1.4.0", date: "2026-11-01", items: ["Add a title Teli doesn’t have from search"]),
        Note(version: "1.3.0", date: "2026-10-28", items: ["Roughly twice as many shows", "Logbook sort, and stats as charts"]),
        Note(version: "1.2.0", date: "2026-10-26", items: ["Rate with good, ok or bad, plus keywords and would watch again"]),
        Note(version: "1.1.0", date: "2026-10-12", items: ["Crews, logbook tabs and filters, fresh feeds on every visit"]),
        Note(version: "1.0.0", date: "2026-10-11", items: ["Teli: log movies and shows, get recommendations, and find something to watch together"]),
    ]

    static var current: String { notes[0].version }

    static func date(_ s: String, style: Date.FormatStyle = .dateTime.month(.wide).day().year()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: s).map { $0.formatted(style) } ?? s
    }
}
