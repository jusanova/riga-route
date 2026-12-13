{-# LANGUAGE OverloadedStrings #-}

module RigaRoute.SearchSpec (spec) where

import qualified Data.Text as T
import Test.Hspec
import Test.Hspec.QuickCheck (prop)
import Test.QuickCheck (NonNegative (..), elements, forAll)

import RigaRoute.Gtfs.Types
import RigaRoute.Search

stop :: T.Text -> T.Text -> Stop
stop sid name = Stop (StopId sid) name 56.95 24.1

stops :: [Stop]
stops =
  [ stop "1" "Centrāltirgus"
  , stop "2" "Centrāltirgus"            -- the other side of the street
  , stop "3" "Centrālā stacija"
  , stop "4" "Brīvības iela"
  , stop "5" "Jugla"
  , stop "6" "Juglas iela"
  , stop "7" "Ķengarags"
  ]

names :: [StopMatch] -> [T.Text]
names = map matchStopName

spec :: Spec
spec = do
  describe "normalize" $ do
    it "removes Latvian diacritics and lowers case" $
      normalize "Ķengarags Ģertrūdes ŠĶŪNIS" `shouldBe` "kengarags gertrudes skunis"
    it "turns punctuation into single spaces" $
      normalize "  Brīvības iela,  centrs. " `shouldBe` "brivibas iela centrs"
    prop "is idempotent" $ \s ->
      let t = T.pack s in normalize (normalize t) `shouldBe` normalize t

  describe "editDistance" $ do
    it "counts one missing letter" $ editDistance "centrltirgus" "centraltirgus" `shouldBe` 1
    it "counts substitutions" $ editDistance "jugla" "jogle" `shouldBe` 2
    prop "is zero only for equal texts" $ \a b ->
      (editDistance (T.pack a) (T.pack b) == 0) `shouldBe` (a == b)
    prop "is symmetric" $ \a b ->
      editDistance (T.pack a) (T.pack b) `shouldBe` editDistance (T.pack b) (T.pack a)

  describe "searchStops" $ do
    it "finds a stop without diacritics" $
      take 1 (names (searchStops 5 "centraltirgus" stops)) `shouldBe` ["Centrāltirgus"]
    it "groups stops that share a name" $
      map (length . matchStops) (take 1 (searchStops 5 "centraltirgus" stops)) `shouldBe` [2]
    it "ranks an exact name before a longer one" $
      names (searchStops 5 "jugla" stops) `shouldBe` ["Jugla", "Juglas iela"]
    it "matches the start of any word" $
      names (searchStops 5 "iela" stops) `shouldBe` ["Brīvības iela", "Juglas iela"]
    it "forgives a typo" $
      names (searchStops 5 "centrltirgus" stops) `shouldBe` ["Centrāltirgus"]
    it "returns nothing for a blank query" $
      searchStops 5 "   " stops `shouldBe` []
    it "returns nothing for an unknown place" $
      searchStops 5 "Vecmīlgrāvis" stops `shouldBe` []
    prop "never returns more than the limit" $ \(NonNegative n) s ->
      length (searchStops n (T.pack s) stops) <= n
    prop "finds every stop by its own name first" $
      forAll (elements stops) $ \target ->
        take 1 (names (searchStops 3 (stopName target) stops)) == [stopName target]
