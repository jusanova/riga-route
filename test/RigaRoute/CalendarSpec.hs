{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.CalendarSpec (spec) where

import qualified Data.Set as Set
import Data.Time.Calendar (DayOfWeek (..), fromGregorian)
import Test.Hspec

import RigaRoute.Calendar
import RigaRoute.Gtfs.Types

weekdays, weekend :: Service
weekdays = Service (ServiceId "work") [Monday .. Friday] (fromGregorian 2026 12 1) (fromGregorian 2026 12 31)
weekend  = Service (ServiceId "rest") [Saturday, Sunday] (fromGregorian 2026 12 1) (fromGregorian 2026 12 31)

exceptions :: [ServiceException]
exceptions =
  -- Friday 25 December: holiday, weekend timetable
  [ ServiceException (ServiceId "work") (fromGregorian 2026 12 25) Removed
  , ServiceException (ServiceId "rest") (fromGregorian 2026 12 25) Added
  ]

runs :: Integer -> Int -> Int -> [ServiceId]
runs y m d = Set.toList (activeServices [weekdays, weekend] exceptions (fromGregorian y m d))

spec :: Spec
spec = do
  describe "activeServices" $ do
    it "runs a weekday service on a weekday" $
      runs 2026 12 18 `shouldBe` [ServiceId "work"]          -- Friday
    it "runs a weekend service on a weekend" $
      runs 2026 12 19 `shouldBe` [ServiceId "rest"]          -- Saturday
    it "applies added and removed dates" $
      runs 2026 12 25 `shouldBe` [ServiceId "rest"]          -- holiday Friday
    it "includes the first and the last day of the range" $ do
      runs 2026 12 1 `shouldBe` [ServiceId "work"]
      runs 2026 12 31 `shouldBe` [ServiceId "work"]
    it "runs nothing outside the date range" $
      runs 2027 1 4 `shouldBe` []
    it "lets a removed date win over an added one" $
      Set.toList (activeServices [] [ ServiceException (ServiceId "x") (fromGregorian 2026 12 1) t
                                    | t <- [Added, Removed] ] (fromGregorian 2026 12 1))
        `shouldBe` []

  describe "serviceCalendar" $
    it "lists consecutive days from the first one" $ do
      let feed = Feed [] [] [] [] [weekdays, weekend] exceptions
      map fst (serviceCalendar feed (fromGregorian 2026 12 31) 3)
        `shouldBe` [fromGregorian 2026 12 31, fromGregorian 2027 1 1, fromGregorian 2027 1 2]
