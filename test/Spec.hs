module Main (main) where

import Test.Hspec (describe, hspec)

import qualified RigaRoute.ExportSpec
import qualified RigaRoute.ParseSpec
import qualified RigaRoute.SearchSpec

main :: IO ()
main = hspec $ do
  describe "GTFS parsing" RigaRoute.ParseSpec.spec
  describe "Stop search"  RigaRoute.SearchSpec.spec
  describe "JSON export"  RigaRoute.ExportSpec.spec
