# Teli for iPhone

A native SwiftUI version of Teli (iOS 17+, Swift 5.9+, one package: Google Mobile Ads). It reads the same
library files as the web app (`../src/data/catalog.json`, `images.json`, `aliases.json`,
`map.json`), and backups move between the two: export from one, import in the other.

## Build it

**With XcodeGen (quickest):**

```sh
brew install xcodegen
cd ios
xcodegen          # writes Teli.xcodeproj from project.yml
open Teli.xcodeproj
```

Pick your team under Signing & Capabilities, choose a simulator or your phone, and run.

**By hand:** in Xcode, File › New › Project › iOS App (SwiftUI, Swift), name it Teli, set the
deployment target to iOS 17, delete the template's `ContentView.swift` and `TeliApp.swift`, then
drag the `Teli/` folder in here into the project. Drag the four JSON files from `../src/data` in too
(tick "Copy items if needed" only if you don't want them to follow web updates), and make sure they're
in the target's Copy Bundle Resources.

## What's in it

| | |
|---|---|
| `TeliApp.swift` | App entry, the router for the settings page and the rate and detail sheets, toasts |
| `Models/Models.swift` | Title, Review (with its note), Rating, AppData (the backup format), Rec |
| `Models/Catalog.swift` | Loads the library, posters and merged ids; poster URLs (Wikimedia thumbnail widths, TVmaze) |
| `Models/Store.swift` | Your data, saved as JSON in Application Support; rate (good, ok, bad, didn't finish), watchlist, hide, notes, import/export |
| `Models/Recommender.swift` | The same recommender as the web app: feature vectors, inverted index, diminishing returns, a varied shuffle that keeps titles like hidden ones off the next page, and Discover |
| `Models/SearchIndex.swift` | Name, director, genre, theme, year and acronym search |
| `Models/SkyData.swift` | The Galaxy map: positions, neighbourhoods and their patches |
| `Models/FlightPath.swift` | The smooth way to fly between two spots on the map (as in `src/lib/flight.ts`) |
| `Models/Version.swift` | Version number and patch notes (keep in step with `src/lib/version.ts`) |
| `Views/AddTitleView.swift` | Add a title Teli doesn't have |
| `Models/Ads.swift`, `Views/AdCard.swift` | Google AdMob native ads, one after every two cards in the row. TestFlight builds show Google's test ads; App Store installs use Teli's own AdMob app ID and native ad unit, set in `project.yml` |
| `Models/NoAds.swift` | The one-time "Remove ads" purchase (StoreKit 2). Needs a non-consumable in-app purchase `com.nicklitvin.teli.noads` in App Store Connect, which also sets the price |
| `Models/AutoSave.swift` | Keeps `Teli auto-save.json` up to date in the app's folder in Files (switch in Settings, on by default), and finds backups there to offer importing |
| `Models/Nudge.swift` | The weekly reminder, a local notification that only comes if Teli hasn't been opened in a week (7 PM, at most 8 in a row). Permission is asked the first time Teli opens; Settings has the switch |
| `Models/Track.swift` | Which controls get used, sent to Mixpanel; events are listed in the main README |
| `Views/GalaxyView.swift` | The home screen, filling the display: the map in a Canvas, your picks as a row of cards (swipe and the map flies from one to the next), and one row with search, filters, zoom and the settings gear. The filter sheet holds For you / Discover / Watched / Saved, sort and rating, type, genres, decades, themes and creators |
| `Views/StatsView.swift` | Your stats (Swift Charts), on their own page, opened from Settings |
| `Views/SettingsView.swift` | The stats and hidden-titles pages, export / import / reset (each confirmed), the guide, version and notes |
| `Views/GuideView.swift` | How Teli works, on one page: shown on first launch and from Settings (keep in step with `src/components/Guide.tsx`) |
| `Views/RateView.swift`, `DetailView.swift`, `Components.swift` | Rating sheet (verdict, a short note, would watch again), title page, shared pieces |

## Library updates

- When the library changes, rebuild the web data first (`npm run catalog`, `npm run images`,
  `npm run map`); the app picks up the new files on its next build.
