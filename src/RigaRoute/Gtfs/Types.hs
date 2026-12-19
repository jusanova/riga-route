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
  ( -- * Identifiers
    StopId (..)
  , RouteId (..)
  , TripId (..)
  , ServiceId (..)
    -- * Timetable data
  , Stop (..)
  , RouteType (..)
  , Route (..)
  , Trip (..)
  , ServiceTime (..)
  , StopTime (..)
  , Service (..)
  , ExceptionType (..)
  , ServiceException (..)
  , Feed (..)
  ) where

import Data.Text (Text)
import Data.Time.Calendar (Day, DayOfWeek)

-- | Identifier of a stop, as given in the @stop_id@ column of @stops.txt@.
newtype StopId = StopId { unStopId :: Text }
  deriving (Eq, Ord, Show)

-- | Identifier of a route (one line, e.g. bus 2), from @routes.txt@.
newtype RouteId = RouteId { unRouteId :: Text }
  deriving (Eq, Ord, Show)

-- | Identifier of a trip (one vehicle run along a route), from @trips.txt@.
newtype TripId = TripId { unTripId :: Text }
  deriving (Eq, Ord, Show)

-- | Identifier of a service: the set of days on which a trip runs.
newtype ServiceId = ServiceId { unServiceId :: Text }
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

-- | Kind of vehicle on a route. Riga has the first three; any other GTFS
-- code is kept as a number.
data RouteType
  = Tram
  | Bus
  | Trolleybus
  | OtherType !Int
  deriving (Eq, Show)

-- | One route (line), e.g. bus 2 "Abrenes iela - Vecmīlgrāvis".
data Route = Route
  { routeId        :: !RouteId
  , routeShortName :: !Text       -- ^ number shown on the vehicle, e.g. "2"
  , routeLongName  :: !Text       -- ^ end points, e.g. "Abrenes iela - Vecmīlgrāvis"
  , routeType      :: !RouteType
  , routeColor     :: !(Maybe Text)  -- ^ background colour, hex without "#"
  , routeTextColor :: !(Maybe Text)  -- ^ text colour, hex without "#"
  }
  deriving (Eq, Show)

-- | One trip: a vehicle running a route once, on the days of its service.
data Trip = Trip
  { tripId       :: !TripId
  , tripRoute    :: !RouteId
  , tripService  :: !ServiceId
  , tripHeadsign :: !(Maybe Text)  -- ^ destination shown on the vehicle
  }
  deriving (Eq, Show)

-- | Time of day as seconds since the start of the service day.
--
-- It can be 24:00:00 or later: a trip that starts at 23:50 and reaches a
-- stop after midnight still belongs to the day it started on.
newtype ServiceTime = ServiceTime { serviceSeconds :: Int }
  deriving (Eq, Ord, Show)

-- | One row of @stop_times.txt@: a trip calling at a stop.
data StopTime = StopTime
  { stTrip      :: !TripId
  , stStop      :: !StopId
  , stSequence  :: !Int          -- ^ order of the stop within the trip
  , stDeparture :: !ServiceTime
  , stPickup    :: !Bool         -- ^ whether passengers may board here
  }
  deriving (Eq, Show)

-- | A weekly pattern from @calendar.txt@: a service runs on the listed
-- weekdays between two dates, both included.
data Service = Service
  { serviceId    :: !ServiceId
  , serviceDays  :: ![DayOfWeek]
  , serviceStart :: !Day
  , serviceEnd   :: !Day
  }
  deriving (Eq, Show)

-- | Whether a date is added to or removed from a service.
data ExceptionType = Added | Removed
  deriving (Eq, Show)

-- | One row of @calendar_dates.txt@: an exception to the weekly pattern,
-- e.g. a holiday.
data ServiceException = ServiceException
  { exService :: !ServiceId
  , exDate    :: !Day
  , exType    :: !ExceptionType
  }
  deriving (Eq, Show)

-- | The parts of a GTFS feed that the program uses.
data Feed = Feed
  { feedStops      :: [Stop]              -- ^ @stops.txt@
  , feedRoutes     :: [Route]             -- ^ @routes.txt@
  , feedTrips      :: [Trip]              -- ^ @trips.txt@
  , feedStopTimes  :: [StopTime]          -- ^ @stop_times.txt@
  , feedServices   :: [Service]           -- ^ @calendar.txt@
  , feedExceptions :: [ServiceException]  -- ^ @calendar_dates.txt@
  }
  deriving (Eq, Show)
