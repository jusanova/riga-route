{- |
Module      : RigaRoute.Gtfs.Types
Description : Domain types for the Riga public transport timetable.

The timetable is published by Rīgas Satiksme in the GTFS format (General
Transit Feed Specification): a ZIP archive of CSV files such as
@stops.txt@, @routes.txt@, @trips.txt@ and @stop_times.txt@.

Every identifier gets its own @newtype@, so a stop id can never be passed
where a trip id is expected: the compiler rejects the mix-up, at no runtime
cost.
-}
module RigaRoute.Gtfs.Types
  ( StopId (..)
  , Stop (..)
  , Feed (..)
  ) where

import Data.Text (Text)

-- | Identifier of a stop, as given in the @stop_id@ column of @stops.txt@.
newtype StopId = StopId { unStopId :: Text }
  deriving (Eq, Ord, Show)

-- | One stop (a platform or pole on one side of the street).
--
-- Stops on opposite sides of a street usually share a name but have
-- different ids, because each one is served by vehicles going one way.
data Stop = Stop
  { stopId   :: !StopId  -- ^ unique identifier
  , stopName :: !Text    -- ^ name shown to passengers, e.g. \"Centrāltirgus\"
  , stopLat  :: !Double  -- ^ latitude in degrees (WGS 84)
  , stopLon  :: !Double  -- ^ longitude in degrees (WGS 84)
  }
  deriving (Eq, Show)

-- | The parts of a GTFS feed that the program uses.
--
-- It grows as features are added: routes, trips and stop times come next,
-- for the route planner.
newtype Feed = Feed
  { feedStops :: [Stop]  -- ^ all stops in the feed
  }
  deriving (Eq, Show)
