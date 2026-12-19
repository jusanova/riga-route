{-# LANGUAGE OverloadedStrings #-}
{- |
Module      : RigaRoute.Export
Description : Writing feed data as JSON for the static web page.

The web page on GitHub Pages cannot run Haskell, so the data it needs is
computed here, when the site is built, and written as JSON files:

  * @stops.json@ – every stop ('stopsToJson');
  * @routes.json@ – every route, by id ('routesToJson');
  * @calendar.json@ – the services running on each of the next days
    ('calendarToJson');
  * @departures\/\<stop id\>.json@ – the departure board of one stop
    ('departuresToJson').

The page then only looks up today's date and the current time.
-}
module RigaRoute.Export
  ( stopsToJson
  , routesToJson
  , calendarToJson
  , departuresToJson
  ) where

import Data.Aeson (Value, encode, object, toJSON, (.=))
import qualified Data.ByteString.Lazy as BL
import qualified Data.Map.Strict as Map
import Data.Set (Set)
import qualified Data.Set as Set
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time.Calendar (Day, showGregorian)

import RigaRoute.Departures (Departure (..))
import RigaRoute.Gtfs.Types

-- | Encodes stops as a JSON array, in the given order.
--
-- Each stop becomes an object with the fields @id@, @name@, @lat@ and
-- @lon@. Names keep their Latvian letters; the output is UTF-8.
stopsToJson :: [Stop] -> BL.ByteString
stopsToJson = encode . map stopObject

stopObject :: Stop -> Value
stopObject s =
  object
    [ "id"   .= unStopId (stopId s)
    , "name" .= stopName s
    , "lat"  .= stopLat s
    , "lon"  .= stopLon s
    ]

-- | Encodes routes as one JSON object keyed by route id:
--
-- @{\"riga_bus_2\": {\"name\": \"2\", \"long\": \"Abrenes iela - Vecmīlgrāvis\",
--   \"type\": \"bus\", \"color\": \"F4B427\", \"textColor\": \"FFFFFF\"}}@
--
-- @color@ and @textColor@ are @null@ when the feed gives none; @type@ is
-- @tram@, @bus@, @trolleybus@ or @other@.
routesToJson :: [Route] -> BL.ByteString
routesToJson routes =
  encode $ Map.fromList [ (unRouteId (routeId r), routeObject r) | r <- routes ]

routeObject :: Route -> Value
routeObject r =
  object
    [ "name"      .= routeShortName r
    , "long"      .= routeLongName r
    , "type"      .= typeName (routeType r)
    , "color"     .= routeColor r
    , "textColor" .= routeTextColor r
    ]
  where
    typeName :: RouteType -> Text
    typeName t = case t of
      Tram        -> "tram"
      Bus         -> "bus"
      Trolleybus  -> "trolleybus"
      OtherType _ -> "other"

-- | Encodes running services per day as one JSON object keyed by date:
--
-- @{\"2026-12-19\": [\"118112\", \"118935\"]}@
calendarToJson :: [(Day, Set ServiceId)] -> BL.ByteString
calendarToJson days =
  encode $ Map.fromList
    [ (T.pack (showGregorian day), map unServiceId (Set.toList services))
    | (day, services) <- days
    ]

-- | Encodes one stop's departures as a JSON array of rows, in the given
-- order. Each row is an array:
--
-- @[seconds, \"route id\", \"destination\", \"service id\"]@
--
-- where @seconds@ counts from the start of the service day and can be
-- 86400 (24:00) or more for trips that run past midnight.
departuresToJson :: [Departure] -> BL.ByteString
departuresToJson = encode . map row
  where
    row d =
      toJSON
        ( serviceSeconds (depTime d)
        , unRouteId (depRoute d)
        , depHeadsign d
        , unServiceId (depService d)
        )
