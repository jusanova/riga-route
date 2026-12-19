{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.DeparturesSpec (spec) where

import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import Data.Text (Text)
import Data.Time.Calendar (addDays, fromGregorian)
import Test.Hspec

import RigaRoute.Departures
import RigaRoute.Gtfs.Types

hm :: Int -> Int -> ServiceTime
hm h m = ServiceTime (h * 3600 + m * 60)

call :: Text -> Text -> Int -> ServiceTime -> StopTime
call trip stop sq t = StopTime (TripId trip) (StopId stop) sq t True

-- Three stops in a row: A - B - C.
feed :: Feed
feed = Feed
  { feedStops = [ Stop (StopId s) n 0 0 | (s, n) <- [("A", "Alfa"), ("B", "Beta"), ("C", "Celms")] ]
  , feedRoutes = []
  , feedTrips =
      [ Trip (TripId "day") (RouteId "bus1") (ServiceId "daily") (Just "Celms")
      , Trip (TripId "night") (RouteId "bus1") (ServiceId "daily") Nothing
      , Trip (TripId "express") (RouteId "bus2") (ServiceId "daily") (Just "Celms")
      ]
  , feedStopTimes =
      -- given out of order on purpose: the stop sequence decides
      [ call "day" "C" 3 (hm 8 10)
      , call "day" "A" 1 (hm 8 0)
      , call "day" "B" 2 (hm 8 5)
      , call "night" "C" 1 (hm 25 10)          -- after midnight
      , call "night" "B" 2 (hm 25 20)
      , call "night" "A" 3 (hm 25 30)
      , call "express" "A" 1 (hm 7 50)
      , (call "express" "B" 2 (hm 7 55)) { stPickup = False }
      , call "express" "C" 3 (hm 8 0)
      , call "ghost" "A" 1 (hm 9 0)            -- trip not in trips.txt
      ]
  , feedServices = []
  , feedExceptions = []
  }

board :: Text -> [(Int, Text)]
board s =
  [ (serviceSeconds (depTime d), depHeadsign d)
  | d <- Map.findWithDefault [] (StopId s) (departuresByStop feed) ]

spec :: Spec
spec = do
  describe "departuresByStop" $ do
    it "lists departures sorted by time" $
      board "A" `shouldBe` [(28200, "Celms"), (28800, "Celms")]
    it "leaves out the last stop of a trip" $
      map fst (board "C") `shouldBe` [90600]
    it "leaves out calls where boarding is not allowed" $
      board "B" `shouldBe` [(29100, "Celms"), (91200, "Alfa")]
    it "uses the last stop's name when a trip has no headsign" $
      lookup 90600 (board "C") `shouldBe` Just "Alfa"
    it "ignores stop times of unknown trips" $
      9 * 3600 `notElem` map fst (board "A") `shouldBe` True

  describe "upcoming" $ do
    let today = fromGregorian 2026 12 19
        yesterday = addDays (-1) today
        deps = Map.findWithDefault [] (StopId "C") (departuresByStop feed)
            ++ Map.findWithDefault [] (StopId "A") (departuresByStop feed)
        runsOn day = Set.fromList [ServiceId "daily" | day == yesterday]
        runsToday day = Set.fromList [ServiceId "daily" | day == today]
    it "shows yesterday's trips that run past midnight" $
      map fst (upcoming runsOn today 0 deps) `shouldBe` [4200]          -- 01:10
    it "skips what has already left" $
      map fst (upcoming runsToday today (8 * 3600) deps) `shouldBe` [28800, 90600]
    it "skips services that do not run" $
      upcoming (const Set.empty) today 0 deps `shouldBe` []
