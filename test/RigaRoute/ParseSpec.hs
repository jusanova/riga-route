{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.ParseSpec (spec) where

import qualified Codec.Archive.Zip as Zip
import qualified Data.ByteString.Lazy as BL
import qualified Data.ByteString.Lazy.Char8 as BLC
import Data.Either (isLeft)
import qualified Data.Text as T
import qualified Data.Text.Encoding as TE
import Test.Hspec

import RigaRoute.Gtfs.Parse
import RigaRoute.Gtfs.Types

-- | Encodes text as UTF-8 bytes, as the real files are.
utf8 :: T.Text -> BL.ByteString
utf8 = BL.fromStrict . TE.encodeUtf8

sampleStops :: BL.ByteString
sampleStops = utf8 $ T.unlines
  [ "stop_id,stop_code,stop_name,stop_lat,stop_lon,location_type"
  , "0101,,Centrāltirgus,56.9437,24.1170,0"
  , "0102,,\"Brīvības iela, centrs\",56.9561,24.1214,0"
  ]

spec :: Spec
spec = do
  describe "parseStops" $ do
    it "reads stops by column name, keeping Latvian letters" $
      fmap (map stopName) (parseStops sampleStops)
        `shouldBe` Right ["Centrāltirgus", "Brīvības iela, centrs"]

    it "reads ids and coordinates" $
      case parseStops sampleStops of
        Right (s : _) -> do
          stopId s `shouldBe` StopId "0101"
          abs (stopLat s - 56.9437) `shouldSatisfy` (< 1e-9)
          abs (stopLon s - 24.1170) `shouldSatisfy` (< 1e-9)
        other -> expectationFailure ("unexpected result: " ++ show other)

    it "ignores a UTF-8 byte order mark at the start" $
      fmap length (parseStops (BL.pack [0xEF, 0xBB, 0xBF] <> sampleStops))
        `shouldBe` Right 2

    it "accepts Windows line endings" $
      fmap length (parseStops (BLC.pack "stop_id,stop_name,stop_lat,stop_lon\r\n1,A,56.9,24.1\r\n"))
        `shouldBe` Right 1

    it "reports a missing required column" $
      parseStops "stop_id,stop_name\n1,A\n" `shouldSatisfy` isLeft

    it "reports a coordinate that is not a number" $
      parseStops "stop_id,stop_name,stop_lat,stop_lon\n1,A,north,24.1\n" `shouldSatisfy` isLeft

  describe "parseFeed" $ do
    it "reads stops.txt from a ZIP archive" $ do
      let archive = Zip.addEntryToArchive (Zip.toEntry "stops.txt" 0 sampleStops) Zip.emptyArchive
      fmap (length . feedStops) (parseFeed (Zip.fromArchive archive)) `shouldBe` Right 2

    it "reads stops.txt from inside one folder in the archive" $ do
      let archive = Zip.addEntryToArchive (Zip.toEntry "gtfs (4)/stops.txt" 0 sampleStops) Zip.emptyArchive
      fmap (length . feedStops) (parseFeed (Zip.fromArchive archive)) `shouldBe` Right 2

    it "does not look deeper than one folder" $ do
      let archive = Zip.addEntryToArchive (Zip.toEntry "a/b/stops.txt" 0 sampleStops) Zip.emptyArchive
      parseFeed (Zip.fromArchive archive) `shouldSatisfy` isLeft

    it "reports an archive without stops.txt" $ do
      let archive = Zip.addEntryToArchive (Zip.toEntry "routes.txt" 0 "") Zip.emptyArchive
      parseFeed (Zip.fromArchive archive) `shouldSatisfy` isLeft

    it "reports bytes that are not a ZIP archive" $
      parseFeed "this is not a zip file" `shouldSatisfy` isLeft
