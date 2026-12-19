# RigaRoute

A timetable for Riga public transport, written in Haskell: find a stop by
name and see its next departures.

It reads the official [Rīgas Satiksme timetable](https://www.rigassatiksme.lv/en/about-us/publishable-information/open-data/)
in GTFS format. It runs as a command-line tool and as a web page:
<https://jusanova.github.io/riga-route/>.
Course project for *Functional Programming*, Transport and Telecommunication
Institute (TSI).

## Features

- Reads the GTFS archive: stops, routes, trips, stop times and service
  calendars.
- Stop search: no Latvian letters needed, typos forgiven.
- Departures from a stop, for today's date, including holidays and trips
  that run past midnight.
- A web page on GitHub Pages with the newest timetable, refreshed daily.

## Project layout

```
riga-route/
├── riga-route.cabal        # what to build, with which libraries
├── src/RigaRoute/          # library: the logic (pure, except reading the file)
│   ├── Gtfs/Types.hs       #   domain types (Stop, Route, Trip, StopTime, …)
│   ├── Gtfs/Parse.hs       #   GTFS ZIP/CSV → typed values
│   ├── Search.hs           #   stop search
│   ├── Calendar.hs         #   which services run on which day
│   ├── Departures.hs       #   departure board of every stop
│   └── Export.hs           #   JSON files for the web page
├── app/Main.hs             # command-line tool for local use
├── web/                    # stop-search and departures page for GitHub Pages
├── .github/workflows/      # build, test and deploy the page
└── test/                   # Hspec + QuickCheck tests
```

## Running locally

Requirements: GHC and Cabal, installed with [GHCup](https://www.haskell.org/ghcup/).

1. Download the GTFS ZIP from the Rīgas Satiksme open data page and save it
   as `data/gtfs.zip`. The `data/` folder is in `.gitignore`: timetable data is
   downloaded, not committed.
2. Build, test and run:

```bash
cabal update                                   # first time only
cabal build
cabal test --test-show-details=direct
cabal run riga-route -- info  data/gtfs.zip
cabal run riga-route -- stops data/gtfs.zip centraltirgus
cabal run riga-route -- departures data/gtfs.zip centraltirgus
cabal run riga-route -- site data/gtfs.zip web
```

On Windows, run `chcp 65001` first so Latvian letters display correctly.

## Web page

The stop search also runs as a static page on GitHub Pages:
<https://jusanova.github.io/riga-route/>.

GitHub Pages can only serve files, not run Haskell. So the workflow in
[.github/workflows/pages.yml](.github/workflows/pages.yml) does the Haskell
part when the site is built:

1. builds the code and runs the Haskell and JavaScript tests;
2. downloads the newest timetable ZIP from the
   [data.gov.lv](https://data.gov.lv/dati/lv/dataset/marsrutu-saraksti-rigas-satiksme-sabiedriskajam-transportam)
   API;
3. runs `riga-route site`, which writes the data the page needs:
   - `stops.json`: every stop;
   - `routes.json`: route numbers, types and colours;
   - `calendar.json`: which services run on each of the next 16 days;
   - `departures/<stop id>.json`: the departure board of each stop;
4. publishes `web/` together with these files.

All timetable logic (which trips call where, which days a service runs,
leaving out the last stop of a trip) is in Haskell. The page only looks up
today's date and the current time in Riga.

It runs on every push to `main`, once a day (to pick up new timetables) and
on demand from the Actions tab. Pull requests are built and tested but not
deployed.

Two small parts are repeated in JavaScript, because they depend on what the
visitor types and when: the stop search ([web/search.js](web/search.js), a
port of `RigaRoute.Search`) and picking the next departures
([web/departures.js](web/departures.js), a port of
`RigaRoute.Departures.upcoming`). Their tests check the same cases as
`SearchSpec.hs` and `DeparturesSpec.hs`, so the two languages stay in step.
To try the page locally:

```bash
cabal run riga-route -- site data/gtfs.zip web
node --test web/search.test.mjs web/departures.test.mjs
python -m http.server --directory web 8000   # then open http://localhost:8000
```

## License

Apache License 2.0, see [LICENSE](LICENSE).
