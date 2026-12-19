{- |
Module      : RigaRoute.Calendar
Description : Which services run on which day.

A trip runs on the days of its service. A service is a weekly pattern
(@calendar.txt@: \"Monday to Friday, from 17 October to 1 December\")
plus exceptions (@calendar_dates.txt@: \"also on this Sunday\", \"not on
this holiday\").
-}
module RigaRoute.Calendar
  ( activeServices
  , serviceCalendar
  ) where

import Data.Set (Set)
import qualified Data.Set as Set
import Data.Time.Calendar (Day, addDays, dayOfWeek)

import RigaRoute.Gtfs.Types

-- | The services that run on a day.
--
-- Parameters:
--
--   * @services@ – the weekly patterns;
--   * @exceptions@ – added and removed dates;
--   * @day@ – the date to check.
--
-- A service runs when the day is in its date range and on one of its
-- weekdays, or when the day is added for it; a removed day always wins.
activeServices :: [Service] -> [ServiceException] -> Day -> Set ServiceId
activeServices services exceptions day =
  (weekly `Set.union` changed Added) `Set.difference` changed Removed
  where
    weekly = Set.fromList
      [ serviceId s
      | s <- services
      , serviceStart s <= day
      , day <= serviceEnd s
      , dayOfWeek day `elem` serviceDays s
      ]
    changed kind = Set.fromList
      [ exService e | e <- exceptions, exDate e == day, exType e == kind ]

-- | The running services for a number of consecutive days.
--
-- Parameters:
--
--   * @feed@ – the timetable;
--   * @firstDay@ – the first date;
--   * @count@ – how many days, @firstDay@ included.
--
-- Returns one entry per day, in date order.
serviceCalendar :: Feed -> Day -> Int -> [(Day, Set ServiceId)]
serviceCalendar feed firstDay count =
  [ (day, activeServices (feedServices feed) (feedExceptions feed) day)
  | offset <- [0 .. count - 1]
  , let day = addDays (fromIntegral offset) firstDay
  ]
