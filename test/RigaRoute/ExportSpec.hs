{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.ExportSpec (spec) where

import Data.Aeson (FromJSON (..), decode, object, withObject, (.:), (.=))
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set
import qualified Data.Text as T
import Data.Time.Calendar (fromGregorian)
import Test.Hspec

import RigaRoute.Departures (Departure (..))
import RigaRoute.Export
import RigaRoute.Gtfs.Types

-- | What the web page reads back from the JSON.
data Row = Row T.Text T.Text Double Double
  deriving (Eq, Show)

instance FromJSON Row where
  parseJSON = withObject "stop" $ \o ->
    Row <$> o .: "id" <*> o .: "name" <*> o .: "lat" <*> o .: "lon"

spec :: Spec
spec = do
  describe "stopsToJson" $ do
    it "writes every stop with id, name and coordinates" $
      decode (stopsToJson [Stop (StopId "0101") "Centrāltirgus" 56.9437 24.117])
        `shouldBe` Just [Row "0101" "Centrāltirgus" 56.9437 24.117]

    it "keeps quotes and commas in names" $
      decode (stopsToJson [Stop (StopId "1") "\"Brīvības iela, centrs\"" 0 0])
        `shouldBe` Just [Row "1" "\"Brīvības iela, centrs\"" 0 0]

    it "writes an empty array for no stops" $
      stopsToJson [] `shouldBe` "[]"

  describe "routesToJson" $
    it "writes routes by id, with type and colours" $
      decode (routesToJson [Route (RouteId "riga_bus_2") "2" "Abrenes iela - Vecmīlgrāvis" Bus (Just "F4B427") Nothing])
        `shouldBe` Just (Map.fromList
          [ ("riga_bus_2" :: T.Text, object
              [ "name" .= ("2" :: T.Text), "long" .= ("Abrenes iela - Vecmīlgrāvis" :: T.Text)
              , "type" .= ("bus" :: T.Text), "color" .= ("F4B427" :: T.Text)
              , "textColor" .= (Nothing :: Maybe T.Text) ]) ])

  describe "calendarToJson" $
    it "writes the services of each day by ISO date" $
      decode (calendarToJson [(fromGregorian 2026 12 19, Set.fromList [ServiceId "a", ServiceId "b"])])
        `shouldBe` Just (Map.fromList [("2026-12-19" :: T.Text, ["a", "b" :: T.Text])])

  describe "departuresToJson" $
    it "writes one array per departure" $
      decode (departuresToJson [Departure (ServiceTime 90600) (RouteId "riga_bus_2") "Jugla" (ServiceId "s")])
        `shouldBe` Just [(90600 :: Int, "riga_bus_2" :: T.Text, "Jugla" :: T.Text, "s" :: T.Text)]
