{-# LANGUAGE OverloadedStrings #-}
{- |
Module      : RigaRoute.Departures
Description : The departure board of every stop.

For each stop: every vehicle that leaves it, with its time, route,
destination and service (the days it runs). Which of these run on a
given day is decided with "RigaRoute.Calendar".

Two kinds of calls are left out, because nobody can board there:

  * calls where boarding is not allowed (@pickup_type@ 1);
  * the last stop of a trip, where the vehicle ends its run.
-}
module RigaRoute.Departures
  ( Departure (..)
  , departuresByStop
  , upcoming
  ) where

import Data.List (sortOn)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Maybe (fromMaybe)
import Data.Set (Set)
import qualified Data.Set as Set
import Data.Text (Text)
import Data.Time.Calendar (Day, addDays)

import RigaRoute.Gtfs.Types

-- | One vehicle leaving a stop.
data Departure = Departure
  { depTime     :: !ServiceTime  -- ^ departure, from the start of the service day
  , depRoute    :: !RouteId
  , depHeadsign :: !Text         -- ^ where the vehicle is going
  , depService  :: !ServiceId    -- ^ the days on which it runs
  }
  deriving (Eq, Show)

-- | Departures from every stop, each list sorted by time (then route).
--
-- The destination is the trip's headsign or, when the feed gives none, the
-- name of the trip's last stop. Stop times of trips missing from
-- @trips.txt@ are ignored.
departuresByStop :: Feed -> Map StopId [Departure]
departuresByStop feed =
  Map.map (sortOn (\d -> (depTime d, depRoute d))) $
    Map.fromListWith (++)
      [ (stStop st, [departure trip lastStop st])
      | calls <- Map.elems callsByTrip
      , let ordered = sortOn stSequence calls
      , (lastStop : _) <- [reverse ordered]
      , Just trip <- [Map.lookup (stTrip lastStop) trips]
      , st <- init ordered
      , stPickup st
      ]
  where
    trips = Map.fromList [ (tripId t, t) | t <- feedTrips feed ]
    stopNames = Map.fromList [ (stopId s, stopName s) | s <- feedStops feed ]
    callsByTrip = Map.fromListWith (++) [ (stTrip st, [st]) | st <- feedStopTimes feed ]

    departure trip lastStop st =
      Departure
        { depTime     = stDeparture st
        , depRoute    = tripRoute trip
        , depHeadsign = fromMaybe lastStopName (tripHeadsign trip)
        , depService  = tripService trip
        }
      where
        lastStopName = Map.findWithDefault "" (stStop lastStop) stopNames

-- | The departures from a stop that are still to come.
--
-- Parameters:
--
--   * @runsOn@ – the services running on a day (see "RigaRoute.Calendar");
--   * @today@ – the current date;
--   * @now@ – seconds since midnight today;
--   * @departures@ – the stop's departures.
--
-- Returns @(seconds since midnight today, departure)@ pairs at or after
-- @now@, earliest first. A trip of yesterday's service that runs past
-- midnight (e.g. at 25:10) counts as leaving today at 01:10.
upcoming :: (Day -> Set ServiceId) -> Day -> Int -> [Departure] -> [(Int, Departure)]
upcoming runsOn today now departures =
  sortOn fst $
    leaving 0 today ++ leaving 86400 (addDays (-1) today)
  where
    leaving shift day =
      [ (t, d)
      | let services = runsOn day
      , d <- departures
      , depService d `Set.member` services
      , let t = serviceSeconds (depTime d) - shift
      , t >= now
      ]
