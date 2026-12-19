{-# LANGUAGE OverloadedStrings #-}
{- |
Module      : RigaRoute.Gtfs.Parse
Description : Reading a GTFS archive into typed values.

All functions that look at file contents are pure: they take bytes and
return either a typed value or an error message. Only 'loadFeed' touches
the file system, and it only reads the file and hands the bytes on. This
keeps the parsing logic testable without any files.

Columns are looked up by name, not by position, so a feed that adds,
removes or reorders optional columns still parses.
-}
module RigaRoute.Gtfs.Parse
  ( -- * Whole feed
    parseFeed
  , loadFeed
    -- * Single files
  , parseStops
  , parseRoutes
  , parseTrips
  , parseStopTimes
  , parseCalendar
  , parseCalendarDates
    -- * Field formats
  , parseServiceTime
  , parseDate
  ) where

import qualified Codec.Archive.Zip as Zip
import Control.Applicative (optional, (<|>))
import Control.Exception (IOException, try)
import qualified Data.ByteString.Lazy as BL
import Data.Csv (FromNamedRecord (..), NamedRecord, Parser, (.:))
import qualified Data.Csv as Csv
import Data.Text (Text)
import qualified Data.Text as T
import qualified Data.Text.Read as TR
import Data.Time.Calendar (Day, DayOfWeek (..), fromGregorianValid)
import qualified Data.Vector as V

import RigaRoute.Gtfs.Types

-- | One row of @stops.txt@. Kept separate from 'Stop' so the domain type
-- does not depend on the CSV library.
newtype StopRow = StopRow { toStop :: Stop }

instance FromNamedRecord StopRow where
  parseNamedRecord r =
    fmap StopRow $
      Stop
        <$> (StopId <$> r .: "stop_id")
        <*> r .: "stop_name"
        <*> r .: "stop_lat"
        <*> r .: "stop_lon"

newtype RouteRow = RouteRow { toRoute :: Route }

instance FromNamedRecord RouteRow where
  parseNamedRecord r =
    fmap RouteRow $
      Route
        <$> (RouteId <$> r .: "route_id")
        <*> (orEmpty <$> optionalText r "route_short_name")
        <*> (orEmpty <$> optionalText r "route_long_name")
        <*> (toRouteType <$> r .: "route_type")
        <*> optionalText r "route_color"
        <*> optionalText r "route_text_color"
    where
      orEmpty = maybe "" id
      toRouteType :: Int -> RouteType
      toRouteType n = case n of
        0  -> Tram
        3  -> Bus
        11 -> Trolleybus
        _  -> OtherType n

newtype TripRow = TripRow { toTrip :: Trip }

instance FromNamedRecord TripRow where
  parseNamedRecord r =
    fmap TripRow $
      Trip
        <$> (TripId <$> r .: "trip_id")
        <*> (RouteId <$> r .: "route_id")
        <*> (ServiceId <$> r .: "service_id")
        <*> optionalText r "trip_headsign"

newtype StopTimeRow = StopTimeRow { toStopTime :: StopTime }

instance FromNamedRecord StopTimeRow where
  parseNamedRecord r = do
    trip      <- TripId <$> r .: "trip_id"
    stop      <- StopId <$> r .: "stop_id"
    seqNo     <- r .: "stop_sequence"
    departure <- optionalText r "departure_time"
    arrival   <- optionalText r "arrival_time"
    pickup    <- optionalText r "pickup_type"
    time <- case departure <|> arrival of
      Nothing -> fail ("stop_time without a time, trip " ++ T.unpack (unTripId trip))
      Just t  -> orFail ("bad time: " ++ T.unpack t) (parseServiceTime t)
    -- 1 means "no pickup"; 2 and 3 mean "by arrangement", still boardable
    pure (StopTimeRow (StopTime trip stop seqNo time (pickup /= Just "1")))

newtype ServiceRow = ServiceRow { toService :: Service }

instance FromNamedRecord ServiceRow where
  parseNamedRecord r = do
    sid   <- ServiceId <$> r .: "service_id"
    days  <- concat <$> mapM weekday
               [ ("monday", Monday), ("tuesday", Tuesday), ("wednesday", Wednesday)
               , ("thursday", Thursday), ("friday", Friday), ("saturday", Saturday)
               , ("sunday", Sunday) ]
    start <- dateField r "start_date"
    end   <- dateField r "end_date"
    pure (ServiceRow (Service sid days start end))
    where
      weekday (column, day) = do
        flag <- r .: column
        pure [day | flag == ("1" :: Text)]

newtype ExceptionRow = ExceptionRow { toException :: ServiceException }

instance FromNamedRecord ExceptionRow where
  parseNamedRecord r = do
    sid  <- ServiceId <$> r .: "service_id"
    date <- dateField r "date"
    kind <- r .: "exception_type"
    ty   <- case kind :: Text of
      "1" -> pure Added
      "2" -> pure Removed
      _   -> fail ("bad exception_type: " ++ T.unpack kind)
    pure (ExceptionRow (ServiceException sid date ty))

-- | A column that may be missing from the file or empty in a row.
optionalText :: NamedRecord -> Csv.Name -> Parser (Maybe Text)
optionalText r column = do
  value <- optional (r .: column)
  pure $ case T.strip <$> value of
    Just t | not (T.null t) -> Just t
    _                       -> Nothing

dateField :: NamedRecord -> Csv.Name -> Parser Day
dateField r column = do
  t <- r .: column
  orFail ("bad date: " ++ T.unpack t) (parseDate t)

orFail :: String -> Maybe a -> Parser a
orFail message = maybe (fail message) pure

-- | Parses a GTFS time, @H:MM:SS@ or @HH:MM:SS@. Hours may be 24 or more
-- for trips that run past midnight.
--
-- >>> parseServiceTime "25:04:00"
-- Just (ServiceTime {serviceSeconds = 90240})
parseServiceTime :: Text -> Maybe ServiceTime
parseServiceTime t =
  case T.splitOn ":" (T.strip t) of
    [h, m, s] -> do
      hours   <- number h
      minutes <- number m
      seconds <- number s
      if minutes < 60 && seconds < 60
        then Just (ServiceTime (hours * 3600 + minutes * 60 + seconds))
        else Nothing
    _ -> Nothing
  where
    number x = case TR.decimal x of
      Right (n, rest) | T.null rest -> Just n
      _                             -> Nothing

-- | Parses a GTFS date, @YYYYMMDD@.
--
-- >>> parseDate "20261219"
-- Just 2026-12-19
parseDate :: Text -> Maybe Day
parseDate t
  | T.length t /= 8 || not (T.all (`elem` ['0' .. '9']) t) = Nothing
  | otherwise =
      fromGregorianValid
        (read (T.unpack (T.take 4 t)))
        (read (T.unpack (T.take 2 (T.drop 4 t))))
        (read (T.unpack (T.drop 6 t)))

-- | Decodes one CSV file of the feed; the file name goes into the error.
decodeFile :: FromNamedRecord row => String -> (row -> a) -> BL.ByteString -> Either String [a]
decodeFile name convert bytes =
  case Csv.decodeByName (stripBom bytes) of
    Left err        -> Left (name ++ ": " ++ err)
    Right (_, rows) -> Right (map convert (V.toList rows))

-- | Parses the contents of @stops.txt@.
--
-- Parameters:
--
--   * @bytes@ – the file contents (UTF-8, with or without a byte order mark).
--
-- Returns the stops in file order, or an error message when a required
-- column (@stop_id@, @stop_name@, @stop_lat@, @stop_lon@) is missing or a
-- coordinate is not a number.
parseStops :: BL.ByteString -> Either String [Stop]
parseStops = decodeFile "stops.txt" toStop

-- | Parses @routes.txt@. Required columns: @route_id@, @route_type@.
parseRoutes :: BL.ByteString -> Either String [Route]
parseRoutes = decodeFile "routes.txt" toRoute

-- | Parses @trips.txt@. Required columns: @trip_id@, @route_id@,
-- @service_id@.
parseTrips :: BL.ByteString -> Either String [Trip]
parseTrips = decodeFile "trips.txt" toTrip

-- | Parses @stop_times.txt@. Required columns: @trip_id@, @stop_id@,
-- @stop_sequence@, and a departure or arrival time in every row.
parseStopTimes :: BL.ByteString -> Either String [StopTime]
parseStopTimes = decodeFile "stop_times.txt" toStopTime

-- | Parses @calendar.txt@: weekly service patterns.
parseCalendar :: BL.ByteString -> Either String [Service]
parseCalendar = decodeFile "calendar.txt" toService

-- | Parses @calendar_dates.txt@: added and removed dates.
parseCalendarDates :: BL.ByteString -> Either String [ServiceException]
parseCalendarDates = decodeFile "calendar_dates.txt" toException

-- | Parses a whole GTFS archive.
--
-- Parameters:
--
--   * @zipBytes@ – the contents of the ZIP file.
--
-- Returns the 'Feed', or an error message when the bytes are not a ZIP
-- archive, a required file is missing, or a file cannot be parsed.
--
-- Required files: @stops.txt@, @routes.txt@, @trips.txt@,
-- @stop_times.txt@. @calendar.txt@ and @calendar_dates.txt@ may be missing
-- (GTFS needs only one of them); a missing one counts as empty.
parseFeed :: BL.ByteString -> Either String Feed
parseFeed zipBytes = do
  archive    <- Zip.toArchiveOrFail zipBytes
  let required name = maybe (Left ("missing file in archive: " ++ name)) Right
                            (file archive name)
      optionalFile name parse = maybe (Right []) parse (file archive name)
  stops      <- parseStops     =<< required "stops.txt"
  routes     <- parseRoutes    =<< required "routes.txt"
  trips      <- parseTrips     =<< required "trips.txt"
  stopTimes  <- parseStopTimes =<< required "stop_times.txt"
  services   <- optionalFile "calendar.txt" parseCalendar
  exceptions <- optionalFile "calendar_dates.txt" parseCalendarDates
  pure (Feed stops routes trips stopTimes services exceptions)
  where
    file archive name = Zip.fromEntry <$> findGtfsEntry name archive

-- | Finds a GTFS file in an archive. The file may sit at the top level or,
-- as happens when someone zips the folder itself, inside one folder
-- (e.g. @gtfs/stops.txt@). A top-level file wins over a nested one.
findGtfsEntry :: FilePath -> Zip.Archive -> Maybe Zip.Entry
findGtfsEntry name archive =
  case Zip.findEntryByPath name archive of
    Just e  -> Just e
    Nothing ->
      case filter inOneFolder (Zip.zEntries archive) of
        (e : _) -> Just e
        []      -> Nothing
  where
    inOneFolder e =
      case break (== '/') (Zip.eRelativePath e) of
        (_, '/' : rest) -> rest == name
        _               -> False

-- | Reads a GTFS ZIP file from disk and parses it.
--
-- Parameters:
--
--   * @path@ – path to the ZIP file.
--
-- Returns the 'Feed', or an error message; a missing or unreadable file is
-- reported as an error value, not thrown as an exception.
loadFeed :: FilePath -> IO (Either String Feed)
loadFeed path = do
  result <- try (BL.readFile path) :: IO (Either IOException BL.ByteString)
  pure $ case result of
    Left err    -> Left ("cannot read " ++ path ++ ": " ++ show err)
    Right bytes -> parseFeed bytes

-- | Removes the UTF-8 byte order mark that some GTFS exporters put at the
-- start of a file; without this the first column would be named
-- \"\\xFEFFstop_id\" and not be found.
stripBom :: BL.ByteString -> BL.ByteString
stripBom bytes
  | BL.take 3 bytes == BL.pack [0xEF, 0xBB, 0xBF] = BL.drop 3 bytes
  | otherwise                                    = bytes
