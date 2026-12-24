# Teli

A Beli-style logbook for movies and TV. Rating something you've watched takes one page:

1. Say whether it was **good**, **ok** or **bad**, or that you **didn't finish** it (that counts against similar titles, though less than bad).
2. Optionally write a short note (up to 100 characters). Ratings from before notes had keywords; those carry over as the note ("Cozy, tense").
3. Tick **would watch again** if you would, then **Finish**.

Ratings from the old ranking system (liked / fine / didn't like, ranked by comparison) carry over as good / ok / bad, marked as needing a review. On the first visit after the change, Teli explains the new system and offers to walk through them one by one (each can be skipped); a banner in the logbook picks the review back up later. Old backup files import the same way.

## Features

- **Galaxy**: Teli's home, filling the whole screen (there are no tabs): the whole library on one map, in the spirit of [Mikey Guinness's movie map](https://mikeyguinness.com/projects/movie-map/). Every title is a dot, placed so similar ones sit together and coloured by its neighbourhood (named after the genre that sets its titles apart; every patch with the same genre counts as one neighbourhood). Your rated titles are bright stars (green, amber, pink or grey-blue for good, ok, bad, didn't finish) joined into constellations with nearby ones, and your watchlist shows as rings. Drag to pan, pinch or scroll to zoom: neighbourhood names show from far out, titles as you zoom in. Names hold their place while the map moves and new ones fade in once it settles. Only things with a name showing can be tapped: a title opens its card, a neighbourhood's name opens a card with picks to try there.
  - **Your picks** are a row of cards at the bottom. Swipe them and the map flies from one title to the next, tied to your finger, pulling back to cross and dropping in to land (`src/lib/flight.ts`); every card in the row glows on the map. Each says why it's there ("Because you liked X") and can be rated, saved or hidden; saving or hiding takes it out of the row, with an undo. Picks are dealt fresh on every visit and leave out your watchlist (`src/lib/deal.ts`): better matches are likelier, titles you've swiped past lately are pushed back, and the row keeps changing subject so liking a few Marvel films doesn't fill it with Marvel. Hide one and the cards ahead are re-dealt without anything related to it for a while; the ones you've been through stay put. With nothing rated yet, the row holds well-known titles to rate.
  - Under the cards, **one row**: search, filters, zoom. **Search** finds titles by name, director or network, genre, tag, year or acronym (`lotr`, `gotg`), and its results take the picks' place in the row (↑ / ↓ step through them). The last card is **Add "…"**, for a title Teli doesn't have: a name, type, year, up to three genres and an optional director or network; if Teli already has it, it offers that one instead. **Zoom**: tap to zoom in (once fully in, back out to the whole map), or drag it up and down.
  - **Filters** narrow the cards and searches, and light up what matches on the map: movies or shows, any mix of genres, decades, themes and creators (any of the picks within a section, and every section you picked from), what you've **Seen**, haven't, or both, and your ratings by verdict or would watch again. **Discover** switches the picks to well-known titles from genres and themes you haven't rated anything in yet. **Uncharted** flies you to a neighbourhood you've barely rated that holds a lot of your recommendations, a different one each tap. **Fresh picks** deals again. **Names** and **Posters** change how the map is drawn (both remembered on the device).
- **Profile** (the button in the Galaxy's top right corner): your logbook (titled with your name once you set one), with Movies and Shows tabs listing good, then ok, then bad, then didn't finish (ones you'd watch again first), with a count of what you've watched (or, on the watchlist, what's to watch), and a bookmark button beside the filters that switches either tab to the movies or shows you saved, newest first. The filter button narrows it by verdict, would watch again and genre, and sorts it by when you rated (newest or oldest; with neither picked it's best first, and with no genre picked it's every genre); a search button finds a title (or words in your notes). Each rated title shows your note under its name. The chart button beside the bookmark swaps the list for charts of the whole tab (filters and search step aside, greyed out, while they're open, and come back as they were after): how many you've rated, in the last 30 days and the share you'd rewatch, a ring of your verdict split, a bar per day for the last 30 days, your top genres as bars, and your watchlist: how much you've saved, how much of it you've watched since (rating something from your watchlist counts), what's still waiting, the average days from saving to watching, and the last 30 days of both. Tapping the bookmark while the charts are open closes them and shows your watchlist. The gear swaps the logbook for **Settings** (the gear becomes a lit close button): your name; export, import and reset (import and reset ask first in a dialog); a "Not interested" page listing hidden titles; and the version with patch notes for each release (`src/lib/version.ts`).
- Space-exploration look: a starfield with nebula glows, glass panels, a violet-to-teal accent, Space Grotesk headings over Inter text. Every list of titles is a big image card with the name and your verdict over the bottom. Respects safe areas and reduced motion.
- Everything runs in the browser, with no server, and your data is kept in `localStorage`. Posters load from TVmaze (shows) and Wikimedia's thumbnail server (everything else), at the size each spot needs. A failed load is retried twice, further apart each time, since it's usually the host asking for a pause; after that, or offline, you see generated art instead.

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

## iOS app

`ios/` holds a native SwiftUI version of Teli (iOS 17+), written to be compiled in Xcode: see `ios/README.md`. It reads the same `catalog.json`, `images.json`, `aliases.json` and `map.json`, so the library and the Galaxy match the web app, and it imports and exports the same backup files.

## Going native later

Everything runs in the frontend and the build uses relative asset paths, so you can drop `dist/` into Electron, or into Capacitor for iOS and Android, without changes. `localStorage` persists in both.
