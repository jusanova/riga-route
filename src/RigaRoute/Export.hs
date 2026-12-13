{-# LANGUAGE OverloadedStrings #-}
{- |
Module      : RigaRoute.Export
Description : Writing feed data as JSON for the static web page.

The web page on GitHub Pages cannot run Haskell, so the stops are exported
once, when the site is built, and the page searches the exported file.
-}
module RigaRoute.Export
  ( stopsToJson
  ) where

import Data.Aeson (Value, encode, object, (.=))
import qualified Data.ByteString.Lazy as BL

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
