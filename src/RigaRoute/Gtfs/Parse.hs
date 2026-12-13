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
  ( parseStops
  , parseFeed
  , loadFeed
  ) where

import qualified Codec.Archive.Zip as Zip
import Control.Exception (IOException, try)
import qualified Data.ByteString.Lazy as BL
import Data.Csv (FromNamedRecord (..), (.:))
import qualified Data.Csv as Csv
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
parseStops bytes =
  case Csv.decodeByName (stripBom bytes) of
    Left err        -> Left ("stops.txt: " ++ err)
    Right (_, rows) -> Right (map toStop (V.toList rows))

-- | Parses a whole GTFS archive.
--
-- Parameters:
--
--   * @zipBytes@ – the contents of the ZIP file.
--
-- Returns the 'Feed', or an error message when the bytes are not a ZIP
-- archive, a required file is missing, or a file cannot be parsed.
parseFeed :: BL.ByteString -> Either String Feed
parseFeed zipBytes = do
  archive <- Zip.toArchiveOrFail zipBytes
  stops   <- parseStops =<< entry archive "stops.txt"
  pure (Feed stops)
  where
    entry archive name =
      maybe (Left ("missing file in archive: " ++ name))
            (Right . Zip.fromEntry)
            (findGtfsEntry name archive)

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
