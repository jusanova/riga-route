# RigaRoute

A cloud service that plans trips on Riga public transport, written in Haskell
and running on AWS.

It reads the official [Rīgas Satiksme timetable](https://www.rigassatiksme.lv/en/about-us/publishable-information/open-data/)
in GTFS format and answers questions about stops, departures and routes.
Course project for *Functional Programming*, Transport and Telecommunication
Institute (TSI).

## Status

| Feature | Status |
| --- | --- |
| Read stops from the GTFS archive | done |
| Stop search (no diacritics needed, forgives typos) | done |
| Stop search web page on GitHub Pages | done |
| Departures from a stop | planned |
| Fastest route between two stops | planned |
| Daily timetable refresh on AWS | planned |
| Questions in plain language (Amazon Bedrock) | planned |

## Project layout

```
riga-route/
├── riga-route.cabal        # what to build, with which libraries
├── src/RigaRoute/          # library: pure logic, no cloud code
│   ├── Gtfs/Types.hs       #   domain types (Stop, StopId, Feed)
│   ├── Gtfs/Parse.hs       #   GTFS ZIP/CSV → typed values
│   └── Search.hs           #   stop search
├── app/Main.hs             # command-line tool for local use
├── web/                    # stop-search page for GitHub Pages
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
cabal run riga-route -- export data/gtfs.zip web/stops.json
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
3. runs `riga-route export` to write all stops to `stops.json`;
4. publishes `web/` together with `stops.json`.

It runs on every push to `main`, once a day (to pick up new timetables) and
on demand from the Actions tab. Pull requests are built and tested but not
deployed.

The page searches in the browser with [web/search.js](web/search.js), a port
of `RigaRoute.Search`. [web/search.test.mjs](web/search.test.mjs) checks the
same cases as `SearchSpec.hs`, so the two stay in step. To try the page
locally:

```bash
cabal run riga-route -- export data/gtfs.zip web/stops.json
node --test web/search.test.mjs
python -m http.server --directory web 8000   # then open http://localhost:8000
```

## License

Apache License 2.0, see [LICENSE](LICENSE).
