{- |
Module      : RigaRoute.Search
Description : Finding stops by name, forgiving missing diacritics and typos.

People type \"centraltirgus\" or \"centrltirgus\" and still mean
\"Centrāltirgus\". The search therefore compares /normalised/ names
(lower case, no Latvian diacritics, no punctuation) and ranks results:

  1. exact name,
  2. name starts with the query,
  3. a word in the name starts with the query,
  4. the query appears somewhere in the name,
  5. the query is within a few typing errors of a word in the name.

Stops with the same name (usually the two sides of a street) are grouped
into one result, so the list shows each place once.

Everything here is a pure function of its arguments.
-}
module RigaRoute.Search
  ( Match (..)
  , StopMatch (..)
  , normalize
  , editDistance
  , matchName
  , searchStops
  ) where

import Data.Char (isAlphaNum)
import Data.Function (on)
import Data.List (groupBy, sortOn)
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import qualified Data.Text as T

import RigaRoute.Gtfs.Types

-- | How well a name matches the query. The constructor order is the ranking:
-- 'Exact' is best, so sorting by 'Match' puts the best results first.
data Match
  = Exact
  | Prefix
  | WordPrefix
  | Contains
  | Fuzzy !Int  -- ^ number of typing errors (fewer is better)
  deriving (Eq, Ord, Show)

-- | One search result: a stop name and all stops that carry it.
data StopMatch = StopMatch
  { matchQuality :: !Match
  , matchStopName :: !Text
  , matchStops   :: ![Stop]
  }
  deriving (Eq, Show)

-- | Normalises text for comparison: lower case, Latvian letters without
-- diacritics, punctuation turned into spaces, single spaces between words.
--
-- >>> normalize "  Brīvības   iela, Ģertrūdes "
-- "brivibas iela gertrudes"
normalize :: Text -> Text
normalize =
  T.unwords . T.words . T.map (keepAlnum . unaccent) . T.toLower
  where
    keepAlnum c
      | isAlphaNum c = c
      | otherwise    = ' '

-- | Replaces a lower-case Latvian letter with its base letter.
unaccent :: Char -> Char
unaccent c = case c of
  'ā' -> 'a'
  'č' -> 'c'
  'ē' -> 'e'
  'ģ' -> 'g'
  'ī' -> 'i'
  'ķ' -> 'k'
  'ļ' -> 'l'
  'ņ' -> 'n'
  'š' -> 's'
  'ū' -> 'u'
  'ž' -> 'z'
  _   -> c

-- | Levenshtein distance: the fewest single-letter insertions, deletions or
-- substitutions that turn one text into the other.
--
-- Computed row by row: each new row of the classic table is a 'scanl' over
-- the previous one, so only one row is kept at a time.
--
-- >>> editDistance "centrltirgus" "centraltirgus"
-- 1
editDistance :: Text -> Text -> Int
editDistance a b = last (foldl nextRow [0 .. length ys] xs)
  where
    xs = T.unpack a
    ys = T.unpack b
    -- each row starts with the row's index, so it is never empty
    nextRow [] _ = []
    nextRow prev@(p : ps) x = scanl step (p + 1) (zip3 ys prev ps)
      where
        step left (y, diag, up) =
          minimum [left + 1, up + 1, diag + if x == y then 0 else 1]

-- | Typing errors tolerated for a query of the given length: none for very
-- short queries (they would match almost anything), more for longer ones.
maxErrors :: Int -> Int
maxErrors n
  | n < 4     = 0
  | n < 8     = 1
  | otherwise = 2

-- | How well a stop name matches a query; both must already be normalised.
--
-- Returns 'Nothing' when the name does not match at all.
matchName :: Text -> Text -> Maybe Match
matchName query name
  | T.null query                        = Nothing
  | query == name                       = Just Exact
  | query `T.isPrefixOf` name           = Just Prefix
  | any (query `T.isPrefixOf`) nameWords = Just WordPrefix
  | query `T.isInfixOf` name            = Just Contains
  | errors <= maxErrors (T.length query) = Just (Fuzzy errors)
  | otherwise                           = Nothing
  where
    nameWords = T.words name
    -- compare with each whole word, and with each word cut to the query's
    -- length, so a typo in an unfinished word still matches
    errors = minimum (editDistance query name : concatMap distances nameWords)
    distances w =
      [ editDistance query w
      , editDistance query (T.take (T.length query) w)
      ]

-- | Searches stops by name.
--
-- Parameters:
--
--   * @limit@ – the most results to return;
--   * @query@ – what the user typed;
--   * @stops@ – all stops of the feed.
--
-- Returns at most @limit@ results, best first; stops that share a name form
-- one result. An empty or blank query returns no results.
searchStops :: Int -> Text -> [Stop] -> [StopMatch]
searchStops limit query stops =
  take limit
    . sortOn (\m -> (matchQuality m, matchStopName m))
    . mapMaybe toMatch
    . groupBy ((==) `on` stopName)
    . sortOn stopName
    $ stops
  where
    q = normalize query
    toMatch [] = Nothing
    toMatch group@(s : _) = do
      quality <- matchName q (normalize (stopName s))
      pure (StopMatch quality (stopName s) group)
