{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.ExportSpec (spec) where

import Data.Aeson (FromJSON (..), decode, withObject, (.:))
import qualified Data.Text as T
import Test.Hspec

import RigaRoute.Export
import RigaRoute.Gtfs.Types

-- | What the web page reads back from the JSON.
data Row = Row T.Text T.Text Double Double
  deriving (Eq, Show)

instance FromJSON Row where
  parseJSON = withObject "stop" $ \o ->
    Row <$> o .: "id" <*> o .: "name" <*> o .: "lat" <*> o .: "lon"

spec :: Spec
spec =
  describe "stopsToJson" $ do
    it "writes every stop with id, name and coordinates" $
      decode (stopsToJson [Stop (StopId "0101") "Centrāltirgus" 56.9437 24.117])
        `shouldBe` Just [Row "0101" "Centrāltirgus" 56.9437 24.117]

    it "keeps quotes and commas in names" $
      decode (stopsToJson [Stop (StopId "1") "\"Brīvības iela, centrs\"" 0 0])
        `shouldBe` Just [Row "1" "\"Brīvības iela, centrs\"" 0 0]

    it "writes an empty array for no stops" $
      stopsToJson [] `shouldBe` "[]"
