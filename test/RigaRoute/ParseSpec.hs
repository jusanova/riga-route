{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.ParseSpec (spec) where

import qualified Codec.Archive.Zip as Zip
import qualified Data.ByteString.Lazy as BL
import qualified Data.ByteString.Lazy.Char8 as BLC
import Data.Either (isLeft)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Data.Time.Calendar (DayOfWeek (..), fromGregorian)
import Test.Hspec

import RigaRoute.Gtfs.Parse
import RigaRoute.Gtfs.Types

-- | Encodes text as UTF-8 bytes, as the real files are.
utf8 :: T.Text -> BL.ByteString
utf8 = BL.fromStrict . TE.encodeUtf8

sampleStops :: BL.ByteString
sampleStops = utf8 $ T.unlines
  [ "stop_id,stop_code,stop_name,stop_lat,stop_lon,location_type"
  , "0101,,Centrāltirgus,56.9437,24.1170,0"
  , "0102,,\"Brīvības iela, centrs\",56.9561,24.1214,0"
  ]

sampleRoutes, sampleTrips, sampleStopTimes, sampleCalendar, sampleCalendarDates :: BL.ByteString
sampleRoutes = utf8 $ T.unlines
  [ "route_id,route_short_name,route_long_name,route_type,route_color,route_text_color"
  , "riga_bus_2,\"2\",\"Abrenes iela - Vecmīlgrāvis\",3,F4B427,FFFFFF"
  , "riga_tram_1,1,Imanta - Jugla,0,,"
  , "riga_trol_3,3,Ķengarags - Centrs,11,,"
  , "ferry,F,Ferry,4,,"
  ]
sampleTrips = utf8 $ T.unlines
  [ "route_id,service_id,trip_id,trip_headsign,direction_id"
  , "riga_bus_2,118112,T1,\"Vecmīlgrāvis\",0"
  , "riga_bus_2,118112,T2,,1"
  ]
sampleStopTimes = utf8 $ T.unlines
  [ "trip_id,arrival_time,departure_time,stop_id,stop_sequence,pickup_type"
  , "T1,23:59:00,24:00:00,0101,1,0"
  , "T1,24:02:00,,0102,2,1"
  , "T2, 7:05:00,7:06:00,0102,1,"
  ]
sampleCalendar = utf8 $ T.unlines
  [ "service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date"
  , "118112,1,1,1,1,1,0,0,20261017,20271201"
  ]
sampleCalendarDates = utf8 $ T.unlines
  [ "service_id,date,exception_type"
  , "118112,20261225,2"
  , "118112,20261227,1"
  ]

-- | A ZIP archive holding the given files.
archiveOf :: [(FilePath, BL.ByteString)] -> BL.ByteString
archiveOf files =
  Zip.fromArchive (foldr (\(name, bytes) -> Zip.addEntryToArchive (Zip.toEntry name 0 bytes)) Zip.emptyArchive files)

-- | All files of a feed, each under the given folder prefix.
feedFiles :: FilePath -> [(FilePath, BL.ByteString)]
feedFiles prefix =
  [ (prefix ++ "stops.txt", sampleStops)
  , (prefix ++ "routes.txt", sampleRoutes)
  , (prefix ++ "trips.txt", sampleTrips)
  , (prefix ++ "stop_times.txt", sampleStopTimes)
  , (prefix ++ "calendar.txt", sampleCalendar)
  , (prefix ++ "calendar_dates.txt", sampleCalendarDates)
  ]

spec :: Spec
spec = do
  describe "parseStops" $ do
    it "reads stops by column name, keeping Latvian letters" $
      fmap (map stopName) (parseStops sampleStops)
        `shouldBe` Right ["Centrāltirgus", "Brīvības iela, centrs"]

    it "reads ids and coordinates" $
      case parseStops sampleStops of
        Right (s : _) -> do
          stopId s `shouldBe` StopId "0101"
          abs (stopLat s - 56.9437) `shouldSatisfy` (< 1e-9)
          abs (stopLon s - 24.1170) `shouldSatisfy` (< 1e-9)
        other -> expectationFailure ("unexpected result: " ++ show other)

    it "ignores a UTF-8 byte order mark at the start" $
      fmap length (parseStops (BL.pack [0xEF, 0xBB, 0xBF] <> sampleStops))
        `shouldBe` Right 2

    it "accepts Windows line endings" $
      fmap length (parseStops (BLC.pack "stop_id,stop_name,stop_lat,stop_lon\r\n1,A,56.9,24.1\r\n"))
        `shouldBe` Right 1

    it "reports a missing required column" $
      parseStops "stop_id,stop_name\n1,A\n" `shouldSatisfy` isLeft

    it "reports a coordinate that is not a number" $
      parseStops "stop_id,stop_name,stop_lat,stop_lon\n1,A,north,24.1\n" `shouldSatisfy` isLeft

  describe "parseServiceTime" $ do
    it "reads HH:MM:SS as seconds" $
      parseServiceTime "07:05:30" `shouldBe` Just (ServiceTime 25530)
    it "accepts one-digit hours and spaces" $
      parseServiceTime " 7:05:00" `shouldBe` Just (ServiceTime 25500)
    it "accepts hours past midnight" $
      parseServiceTime "25:04:00" `shouldBe` Just (ServiceTime 90240)
    it "rejects bad minutes and other text" $ do
      parseServiceTime "07:65:00" `shouldBe` Nothing
      parseServiceTime "7:05" `shouldBe` Nothing
      parseServiceTime "noon" `shouldBe` Nothing

  describe "parseDate" $ do
    it "reads YYYYMMDD" $
      parseDate "20261219" `shouldBe` Just (fromGregorian 2026 12 19)
    it "rejects impossible and malformed dates" $ do
      parseDate "20260230" `shouldBe` Nothing
      parseDate "2026-12-19" `shouldBe` Nothing

  describe "parseRoutes" $
    it "reads numbers, names, types and colours" $
      fmap (map (\r -> (routeShortName r, routeType r, routeColor r))) (parseRoutes sampleRoutes)
        `shouldBe` Right
          [ ("2", Bus, Just "F4B427")
          , ("1", Tram, Nothing)
          , ("3", Trolleybus, Nothing)
          , ("F", OtherType 4, Nothing)
          ]

  describe "parseTrips" $
    it "treats an empty headsign as missing" $
      fmap (map tripHeadsign) (parseTrips sampleTrips) `shouldBe` Right [Just "Vecmīlgrāvis", Nothing]

  describe "parseStopTimes" $ do
    it "reads times, falling back to the arrival time" $
      fmap (map (serviceSeconds . stDeparture)) (parseStopTimes sampleStopTimes)
        `shouldBe` Right [86400, 86520, 25560]
    it "reads pickup_type 1 as no boarding, empty as boarding" $
      fmap (map stPickup) (parseStopTimes sampleStopTimes) `shouldBe` Right [True, False, True]
    it "reports a row without any time" $
      parseStopTimes "trip_id,arrival_time,departure_time,stop_id,stop_sequence\nT,,,1,1\n"
        `shouldSatisfy` isLeft

  describe "parseCalendar" $
    it "reads weekdays and the date range" $
      parseCalendar sampleCalendar `shouldBe` Right
        [ Service (ServiceId "118112") [Monday, Tuesday, Wednesday, Thursday, Friday]
                  (fromGregorian 2026 10 17) (fromGregorian 2027 12 1) ]

  describe "parseCalendarDates" $ do
    it "reads added and removed dates" $
      fmap (map exType) (parseCalendarDates sampleCalendarDates) `shouldBe` Right [Removed, Added]
    it "reports an unknown exception type" $
      parseCalendarDates "service_id,date,exception_type\n1,20261225,3\n" `shouldSatisfy` isLeft

  describe "parseFeed" $ do
    it "reads all files from a ZIP archive" $
      case parseFeed (archiveOf (feedFiles "")) of
        Right feed -> do
          length (feedStops feed) `shouldBe` 2
          length (feedRoutes feed) `shouldBe` 4
          length (feedTrips feed) `shouldBe` 2
          length (feedStopTimes feed) `shouldBe` 3
          length (feedServices feed) `shouldBe` 1
          length (feedExceptions feed) `shouldBe` 2
        Left err -> expectationFailure err

    it "reads the files from inside one folder in the archive" $
      fmap (length . feedStops) (parseFeed (archiveOf (feedFiles "gtfs (4)/"))) `shouldBe` Right 2

    it "does not look deeper than one folder" $
      parseFeed (archiveOf (feedFiles "a/b/")) `shouldSatisfy` isLeft

    it "treats missing calendar files as empty" $
      fmap feedServices (parseFeed (archiveOf (take 4 (feedFiles "")))) `shouldBe` Right []

    it "reports an archive without stops.txt" $
      parseFeed (archiveOf (drop 1 (feedFiles ""))) `shouldSatisfy` isLeft

    it "reports an archive without stop_times.txt" $
      parseFeed (archiveOf (filter ((/= "stop_times.txt") . fst) (feedFiles ""))) `shouldSatisfy` isLeft

    it "reports bytes that are not a ZIP archive" $
      parseFeed "this is not a zip file" `shouldSatisfy` isLeft
