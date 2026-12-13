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
```

On Windows, run `chcp 65001` first so Latvian letters display correctly.

## License

Apache License 2.0, see [LICENSE](LICENSE).
