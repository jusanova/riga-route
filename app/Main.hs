{- |
Module      : Main
Description : Command-line interface for trying RigaRoute locally.

Usage:

@
cabal run riga-route -- stops data/gtfs.zip centraltirgus
cabal run riga-route -- info  data/gtfs.zip
@

This program only reads arguments, calls the library and prints results.
Later the same library functions are called from AWS Lambda instead.
-}
module Main (main) where

import Data.List (intercalate)
import qualified Data.Text as T
import qualified Data.Text.IO as TIO
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, hSetEncoding, stderr, stdout, utf8)

import RigaRoute.Gtfs.Parse (loadFeed)
import RigaRoute.Gtfs.Types
import RigaRoute.Search

main :: IO ()
main = do
  hSetEncoding stdout utf8
  hSetEncoding stderr utf8
  args <- getArgs
  case args of
    ["info", path]                       -> withFeed path printInfo
    ("stops" : path : query@(_ : _))     -> withFeed path (printMatches (unwords query))
    _                                    -> usage

-- | Loads the feed, or prints the error and exits with code 1.
withFeed :: FilePath -> (Feed -> IO ()) -> IO ()
withFeed path action = do
  result <- loadFeed path
  case result of
    Left err   -> hPutStrLn stderr ("Error: " ++ err) >> exitFailure
    Right feed -> action feed

printInfo :: Feed -> IO ()
printInfo feed =
  putStrLn ("Stops: " ++ show (length (feedStops feed)))

printMatches :: String -> Feed -> IO ()
printMatches query feed =
  case searchStops 10 (T.pack query) (feedStops feed) of
    []      -> putStrLn ("No stops match \"" ++ query ++ "\".")
    matches -> mapM_ printMatch matches
  where
    printMatch m = do
      let ids = map (T.unpack . unStopId . stopId) (matchStops m)
      TIO.putStr (matchStopName m)
      putStrLn ("  [" ++ show (matchQuality m) ++ "]  ids: " ++ intercalate ", " ids)

usage :: IO ()
usage = do
  hPutStrLn stderr $ unlines
    [ "Usage:"
    , "  riga-route info  <gtfs.zip>"
    , "  riga-route stops <gtfs.zip> <query>"
    ]
  exitFailure
