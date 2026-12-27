# Teli

A Beli-style logbook for movies and TV. Rating something you've watched takes one page:

1. Say whether it was **good**, **ok** or **bad**, or that you **didn't finish** it (that counts against similar titles, though less than bad).
2. Optionally write a short note (up to 100 characters). Ratings from before notes had keywords; those carry over as the note ("Cozy, tense").
3. Tick **would watch again** if you would, then **Finish**.

Ratings from the old ranking system (liked / fine / didn't like, ranked by comparison) carry over as good / ok / bad, marked as needing a review. On the first visit after the change, Teli explains the new system and offers to walk through them one by one (each can be skipped); a row in Settings picks the review back up later. Old backup files import the same way.

## Features

- **Galaxy**: Teli's home, filling the whole screen (there are no tabs): the whole library on one map, in the spirit of [Mikey Guinness's movie map](https://mikeyguinness.com/projects/movie-map/). Every title is a dot, placed so similar ones sit together and coloured by its neighbourhood (named after the genre that sets its titles apart; every patch with the same genre counts as one neighbourhood). Your rated titles are bright stars (green, amber, pink or grey-blue for good, ok, bad, didn't finish) joined into constellations with nearby ones, and your watchlist shows as rings. Drag to pan, pinch or scroll to zoom: neighbourhood names show from far out, titles as you zoom in, each with a small poster. Names hold their place while the map moves and new ones fade in once it settles. Only things with a name showing can be tapped: a title opens its card, a neighbourhood's name picks its genre in the filters, so the row of cards becomes that genre (tap it again to drop it).
  - **Your picks** are a row of cards at the bottom. Swipe them and the map flies from one title to the next, tied to your finger, pulling back to cross and dropping in to land (`src/lib/flight.ts`); every card in the row glows on the map. Each says why it's there ("Because you liked X") and can be rated, saved or hidden, right in the row: it stays where it is and shows what you did, so you can swipe back to it. Picks are dealt fresh on every visit and leave out your watchlist (`src/lib/deal.ts`): better matches are likelier, titles you've swiped past lately are pushed back, and the row keeps changing subject so liking a few Marvel films doesn't fill it with Marvel. Hide one and the cards ahead are re-dealt without anything related to it for a while; the ones you've been through stay put, in searches too. With nothing rated yet, the row holds well-known titles to rate.
  - Under the cards, **one row**: search, filters, zoom, settings (zoom and settings step aside while there's text in the search). **Search** finds titles by name, director or network, genre, tag, year or acronym (`lotr`, `gotg`), and its results take the picks' place in the row (↑ / ↓ step through them). The last card is **Add "…"**, for a title Teli doesn't have: a name, type, year, up to three genres and an optional director or network; if Teli already has it, it offers that one instead. **Zoom**: tap to zoom in (once fully in, back out to the whole map), slide on it up or right to zoom in and down or left to zoom out, or double-tap for the whole map.
  - **Filters** (a sheet, with a button that counts the cards you'll get as you pick) start with what the cards are, one at a time: **For you** (your picks), **Discover** (well-known titles from genres and themes you haven't rated anything in yet), **Watched** (what you've rated, with only those on the map and in searches, by verdict or would watch again too; each card shows when you rated it and your note, and searches look in your notes) or **Saved** (your watchlist, with only those on the map). Watched and Saved sort by **Recent** or **Oldest**, and Watched by **Best** (good first). Each card carries the icon of the one you're in. Everything below narrows whichever is on, and lights up what matches on the map: movies or shows, any mix of genres, decades, themes and creators (any of the picks within a section, and every section you picked from).
  - **Ads**: an ad after every two cards in the row, not in searches; swipe past it like any card, and the map waits at the title before. The web uses Google AdSense (IDs in `src/lib/ads.ts`, plus `public/ads.txt`; no ads until the ad unit is filled in), the iOS app Google AdMob (IDs in `ios/project.yml`). On iPhone, "Remove ads" on each ad (and in Settings) opens the App Store payment screen for a one-time purchase that takes them out for good.
- **Settings** (the gear at the end of the Galaxy's bottom row): **Your stats**, the first row, opens a page of its own: how many you've rated, in the last 30 days and the share you'd rewatch, a ring of your verdict split, a bar per day for the last 30 days, and your top genres. Below that row: export, import and reset (import and reset ask first in a dialog); a "Not interested" page listing hidden titles; the **guide**; and the version with its patch notes, earlier releases folded away (`src/lib/version.ts`).
- **Guide**: one page on how Teli works (`src/components/Guide.tsx`), shown the first time you open it with nothing rated, saved or hidden, and from Settings after that.
- Space-exploration look: a starfield with nebula glows, glass panels, a violet-to-teal accent, Space Grotesk headings over Inter text. Every list of titles is a big image card with the name and your verdict over the bottom. Respects safe areas and reduced motion.
- Everything runs in the browser, with no server of its own, and your data is kept in `localStorage`. Posters load from TVmaze (shows) and Wikimedia's thumbnail server (everything else), at the size each spot needs. A failed load is retried twice, further apart each time, since it's usually the host asking for a pause; after that, or offline, you see generated art instead.

## Run

```bash
npm install
npm run dev       # http://localhost:5173
npm run build     # static build in dist/ (relative paths, so it works from file://)
```

## Catalog

The library has about 30,500 titles (22,100 movies, 8,400 shows) from two sources:

- [`data/catalog.txt`](data/catalog.txt): about 930 hand-written titles, one per line.
- `data/wikidata.json`: films and series pulled from Wikidata by `npm run wikidata`. A title is included when it has an English Wikipedia article and articles in many other languages (20+ for films, 10+ for series), which works well as a popularity filter. Plenty of popular titles are only written up in a few languages (reality, British panel shows, new streaming series, American comedies and genre films), so a series with 3–9 still gets in when its English article averages 120+ views a day over the last 60 days, and a film with 6–19 when it averages 40+. Films that haven't been released yet are skipped. The page views are cached for a week in `node_modules/.cache`, so a rerun is quick. Series include TV and web series, miniseries, animated and anime series, and TV programs (most reality and game shows); an anime with no English article of its own comes in under its manga's or light novel's article. `npm run wikidata -- --only tv` (or `--only movie`) refreshes just one kind. Titles already in the file keep their ids and are never dropped, so saved ratings stay attached. Wikidata's fine-grained genres ("heist film", "space opera") are mapped onto Teli's 21 genres and kept as themes, along with the title's main subjects and franchise.

Lines in `catalog.txt` look like this:

```
Title|Year|M or T|Genre,Genre|tag,tag|Director or Network
```

Run `npm run catalog` to merge both into `src/data/catalog.json` (about 4.8 MB). It validates genres, rejects duplicates, and skips Wikidata titles that are already in `catalog.txt`. Wikidata titles that share a Wikipedia image with an earlier title (Se7en / Seven) are merged into it, and `src/data/aliases.json` maps the dropped ids so saved ratings follow. Different titles that would get the same id (Big Brother, American and British, both 2000) are told apart by their article name (`t-big-brother-2000-british`); the one already in the catalog keeps the plain id.

Titles added by hand are saved with your data (`custom` in localStorage and backups) under a `u-` id, and join the catalog when the app loads. When a catalog update ships the same title (same type and name, year within one year for movies or two for shows), the hand-added copy is dropped and its rating, watchlist spot and "not interested" mark move to the real entry automatically.

Then run `npm run images` to find images for any new titles. Shows get their poster from [TVmaze](https://www.tvmaze.com/api), matched by name and premiere year against its whole show index (downloaded once, cached for a week), because Wikipedia often only has a title card, logo or manga cover for a series. Everything else gets the lead image of its Wikipedia article: the script checks the article's short description to confirm it's the right film or series and year (titles from Wikidata already know their article) and stores a short file path in `src/data/images.json`. The app turns that path into a link to one of the thumbnail widths Wikimedia keeps ready (120, 250, 330 or 500 px), because it refuses other widths and heavily rate-limits sites that load full-size originals. This step needs network access, but the app itself makes no API calls. Use `npm run images -- --all` to look up every title again.

Finally run `npm run map` to lay the catalog out for the Galaxy (about a minute). It turns each title into a vector of its genres, themes, director or network, decade and type, flattens those to 2D with UMAP (via `umap-js`), turns the map so its long side runs top to bottom, nudges apart titles that land on top of each other, and splits it into about 140 small patches with k-means (on position plus a little of each title's genres, so a patch doesn't straddle two islands), each named after the genre most of it shares. A title in a patch of a genre it doesn't have moves to a nearby patch of one of its own genres, so about 97% of titles sit in one of their genres. The layout is cached in `node_modules/.cache`, so re-running after a naming change takes seconds. Patches with the same name become one neighbourhood, so there's one "Comedy" rather than "Comedy", "Comedy & Western" and "Comedy shows". `src/data/map.json` (about 0.2 MB) lines up with the catalog by position, so rebuild it after every `npm run catalog`; if the counts disagree the Galaxy asks for a rebuild instead of showing a wrong map.

## How recommendations work

`src/lib/recommend.ts` turns each title into a weighted feature vector built from its genres, tags, director or network, type and decade. Similarity between titles is cosine similarity. A candidate's score comes from its similarity to the titles you've rated, each weighted by your verdict: good pulls similar titles up (more if you'd watch it again), ok barely moves them, and bad pushes them down. Agreeing ratings add up with diminishing returns (the closest counts in full, the next half, the next a quarter), so a cluster of favourites from one franchise doesn't drown everything else out. Themes spelled more than one way (`mcu` and `Marvel Cinematic Universe`) count as one.

## Usage tracking

Both apps send which controls get used to Teli's own [Mixpanel project](https://mixpanel.com/project/4094708) (`src/lib/track.ts`, `ios/Teli/Models/Track.swift`; keep them in step). No SDK, no account: a random ID per install, and never a title, a search's words or a note (`feedback` is the one text it sends: a message someone wrote to us). Events wait on the device while offline. Every event has `platform`, `app_version` and `test_build` (localhost, debug and TestFlight builds): filter on `test_build = false` for real people.

| Event | Properties |
| --- | --- |
| `app_open` | `rated`, `saved`, `hidden` (counts), `ads_removed` (iPhone) |
| `app_close` | `seconds`, `cards_swiped`, `ads_seen`, `map_drags`, `map_pinches` |
| `filter` | `section` (Show me, Sort, Rating, Type, Genres, Decades, Themes, Creators), `value`, `on`, `from` (filters, map, last card) |
| `filters_open`, `filters_close`, `filters_reset` | `filters_on`; `from` for reset |
| `search` | `results`, `within`, `filters_on` |
| `zoom` | `how` (tap in, tap out, double tap, slide) |
| `map_tap` | `in_row` |
| `title_open` | `from` (For you, Discover, Watched, Saved, Search, map, details) |
| `rate`, `rating_removed` | `verdict`, `again`, `note` (yes or no), `edit` |
| `save`, `hide` | `on`, `from` (card, details, settings) |
| `add_title_open`, `add_title` | `added` |
| `guide_open` | `from` (first visit, settings) |
| `update_offer` (iPhone) | `choice` (update, skip, later) |
| `review_ask`, `review_answer`, `review_link` (iPhone) | `answer` (yes, no, closed) |
| `feedback` (iPhone) | `message`, plus `message_2`, `message_3` past Mixpanel's 255 bytes |
| `settings_open`, `stats_open`, `hidden_titles_open`, `earlier_updates_open`, `backup_export`, `backup_import`, `reset_everything` | |
| `remove_ads_ask`, `remove_ads_result`, `remove_ads_restore` (iPhone) | `from` (ad, settings); `value` (bought, cancelled, pending, failed, unavailable); `found` |

## Asking for a review (iPhone)

"Enjoying Teli?" comes up after three new ratings, at least 30 seconds after the last one, once the map has been left alone for 8 seconds with nothing open. Not in the first 3 days, at most every 4 months, three times ever, and never again after a yes (`ios/Teli/Models/ReviewTiming.swift`, `ReviewPrompt.swift`). **Yes** shows Apple's own rating pop-up, which never appears in TestFlight. **Not really** opens a box whose text goes to Mixpanel as `feedback`. App Review Guideline 3 bans filtering who gets to review, so that box also links to the App Store review page: keep it. Before the first App Store release with this (1.20.0), add **Customer Support** (analytics, not linked, no tracking) to App Privacy.

## iOS app

`ios/` holds a native SwiftUI version of Teli (iOS 17+), written to be compiled in Xcode: see `ios/README.md`. It reads the same `catalog.json`, `images.json`, `aliases.json` and `map.json`, so the library and the Galaxy match the web app, and it imports and exports the same backup files.

## Going native later

Everything runs in the frontend and the build uses relative asset paths, so you can drop `dist/` into Electron, or into Capacitor for iOS and Android, without changes. `localStorage` persists in both.

## App Store listing in other languages

`ios/listing/metadata/<language>` holds the name, subtitle, keywords and texts for the 20 or so countries with the most App Store downloads; `en-US` is the source. Keywords come from what the App Store's search field suggests in each country, not from translating the English ones. `ios/listing/captions/<language>.json` holds the screenshot captions, which `ios/listing/localize.mjs` puts on the English pictures when `app-store.yml` runs. When the English listing changes, change the others too. The app itself is in English, and each translated description says so.

`node ios/listing/header.mjs` draws the picture for the top of the product page and for search results (iOS 27 and later), one per language, into `ios/listing/header/` (not committed). Nothing uploads it: add it by hand in App Store Connect.
