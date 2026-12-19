{- |
Module      : Main
Description : Command-line interface for trying RigaRoute locally.

Usage:

@
cabal run riga-route -- info       data/gtfs.zip
cabal run riga-route -- stops      data/gtfs.zip centraltirgus
cabal run riga-route -- departures data/gtfs.zip centraltirgus
cabal run riga-route -- site       data/gtfs.zip web
@

This program only reads arguments, calls the library and prints results.
Later the same library functions are called from AWS Lambda instead.
-}
module Main (main) where

import qualified Data.ByteString.Lazy as BL
import Data.List (intercalate)
import qualified Data.Map.Strict as Map
import qualified Data.Text as T
import qualified Data.Text.IO as TIO
import Data.Time.Calendar (addDays)
import Data.Time.Clock (getCurrentTime, utctDay)
import Data.Time.LocalTime
  (LocalTime (..), ZonedTime (..), getZonedTime, timeOfDayToTime)
import System.Directory (createDirectoryIfMissing)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.FilePath ((<.>), (</>))
import System.IO (hPutStrLn, hSetEncoding, stderr, stdout, utf8)
import Text.Printf (printf)

import RigaRoute.Calendar (activeServices, serviceCalendar)
import RigaRoute.Departures
import RigaRoute.Export
import RigaRoute.Gtfs.Parse (loadFeed)
import RigaRoute.Gtfs.Types
import RigaRoute.Search

main :: IO ()
main = do
  hSetEncoding stdout utf8
  hSetEncoding stderr utf8
  args <- getArgs
  case args of
    ["info", path]                       -> withFeed path printInfo
    ("stops" : path : query@(_ : _))     -> withFeed path (printMatches (unwords query))
    ("departures" : path : query@(_ : _)) -> withFeed path (printDepartures (unwords query))
    ["site", path, out]                  -> withFeed path (writeSite out)
    _                                    -> usage

-- | Loads the feed, or prints the error and exits with code 1.
withFeed :: FilePath -> (Feed -> IO ()) -> IO ()
withFeed path action = do
  result <- loadFeed path
  case result of
    Left err   -> hPutStrLn stderr ("Error: " ++ err) >> exitFailure
    Right feed -> action feed

printInfo :: Feed -> IO ()
printInfo feed = do
  putStrLn ("Stops:      " ++ show (length (feedStops feed)))
  putStrLn ("Routes:     " ++ show (length (feedRoutes feed)))
  putStrLn ("Trips:      " ++ show (length (feedTrips feed)))
  putStrLn ("Stop times: " ++ show (length (feedStopTimes feed)))
  putStrLn ("Services:   " ++ show (length (feedServices feed)))

-- | Days of services written to calendar.json. The site is rebuilt daily;
-- the extra days keep it working if a rebuild fails for a while.
calendarDays :: Int
calendarDays = 16

-- | Writes the data files of the web page into a folder: stops.json,
-- routes.json, calendar.json and departures/<stop id>.json.
--
-- The calendar starts yesterday (in UTC), so the page also knows which of
-- yesterday's trips are still running after midnight in Riga.
writeSite :: FilePath -> Feed -> IO ()
writeSite out feed = do
  today <- utctDay <$> getCurrentTime
  let boards = departuresByStop feed
      depDir = out </> "departures"
  createDirectoryIfMissing True depDir
  BL.writeFile (out </> "stops.json") (stopsToJson (feedStops feed))
  BL.writeFile (out </> "routes.json") (routesToJson (feedRoutes feed))
  BL.writeFile (out </> "calendar.json")
    (calendarToJson (serviceCalendar feed (addDays (-1) today) calendarDays))
  mapM_ (\(sid, deps) -> BL.writeFile (depDir </> T.unpack (unStopId sid) <.> "json") (departuresToJson deps))
        (Map.toList boards)
  printf "Wrote %d stops, %d routes, %d departure boards (%d departures) to %s\n"
    (length (feedStops feed)) (length (feedRoutes feed)) (Map.size boards)
    (sum (map length (Map.elems boards))) out

-- | Prints the next departures from the best-matching stop name, using
-- this computer's clock (run it in Riga time).
printDepartures :: String -> Feed -> IO ()
printDepartures query feed =
  case searchStops 1 (T.pack query) (feedStops feed) of
    [] -> putStrLn ("No stops match \"" ++ query ++ "\".")
    (m : _) -> do
      ZonedTime (LocalTime today time) _ <- getZonedTime
      let now = floor (timeOfDayToTime time) :: Int
          boards = departuresByStop feed
          runsOn = activeServices (feedServices feed) (feedExceptions feed)
          routes = Map.fromList [ (routeId r, r) | r <- feedRoutes feed ]
          next = take 15 $ upcoming runsOn today now
                   (concat [ Map.findWithDefault [] (stopId s) boards | s <- matchStops m ])
      TIO.putStrLn (matchStopName m)
      if null next
        then putStrLn "  No more departures today."
        else mapM_ (printRow routes) next
  where
    printRow routes (t, d) = do
      -- after 24:00 the clock starts again (25:10 is 01:10 tomorrow)
      let hours   = (t `div` 3600) `mod` 24
          minutes = (t `div` 60) `mod` 60
          route   = maybe (T.unpack (unRouteId (depRoute d))) describe (Map.lookup (depRoute d) routes)
      printf "  %02d:%02d  %-14s " hours minutes route
      TIO.putStrLn (depHeadsign d)
    describe r = kind (routeType r) ++ " " ++ T.unpack (routeShortName r)
    kind :: RouteType -> String
    kind t = case t of
      Tram        -> "tram"
      Bus         -> "bus"
      Trolleybus  -> "trolleybus"
      OtherType _ -> "route"

printMatches :: String -> Feed -> IO ()
printMatches query feed =
  case searchStops 10 (T.pack query) (feedStops feed) of
    []      -> putStrLn ("No stops match \"" ++ query ++ "\".")
    matches -> mapM_ printMatch matches
  where
    printMatch m = do
      let ids = map (T.unpack . unStopId . stopId) (matchStops m)
      TIO.putStr (matchStopName m)
      putStrLn ("  [" ++ show (matchQuality m) ++ "]  ids: " ++ intercalate ", " ids)

usage :: IO ()
usage = do
  hPutStrLn stderr $ unlines
    [ "Usage:"
    , "  riga-route info  <gtfs.zip>"
    , "  riga-route stops <gtfs.zip> <query>"
    , "  riga-route departures <gtfs.zip> <stop name>"
    , "  riga-route site  <gtfs.zip> <folder>"
    ]
  exitFailure
