// Tests for web/search.js: the same cases as test/RigaRoute/SearchSpec.hs,
// so the web page and the Haskell library agree. Run: node --test web/search.test.mjs

import assert from "node:assert/strict";
import { test } from "node:test";

import { editDistance, groupStops, normalize, searchStops } from "./search.js";

const stop = (id, name) => ({ id, name, lat: 56.95, lon: 24.1 });

const groups = groupStops([
  stop("1", "Centrāltirgus"),
  stop("2", "Centrāltirgus"), // the other side of the street
  stop("3", "Centrālā stacija"),
  stop("4", "Brīvības iela"),
  stop("5", "Jugla"),
  stop("6", "Juglas iela"),
  stop("7", "Ķengarags"),
]);

const names = (query, limit = 5) => searchStops(limit, query, groups).map((m) => m.name);

test("normalize removes Latvian diacritics and lowers case", () => {
  assert.equal(normalize("Ķengarags Ģertrūdes ŠĶŪNIS"), "kengarags gertrudes skunis");
});

test("normalize turns punctuation into single spaces", () => {
  assert.equal(normalize("  Brīvības iela,  centrs. "), "brivibas iela centrs");
});

test("editDistance counts missing letters and substitutions", () => {
  assert.equal(editDistance("centrltirgus", "centraltirgus"), 1);
  assert.equal(editDistance("jugla", "jogle"), 2);
  assert.equal(editDistance("", "abc"), 3);
});

test("finds a stop without diacritics", () => {
  assert.deepEqual(names("centraltirgus").slice(0, 1), ["Centrāltirgus"]);
});

test("groups stops that share a name", () => {
  assert.equal(searchStops(5, "centraltirgus", groups)[0].stops.length, 2);
});

test("ranks an exact name before a longer one", () => {
  assert.deepEqual(names("jugla"), ["Jugla", "Juglas iela"]);
});

test("matches the start of any word", () => {
  assert.deepEqual(names("iela"), ["Brīvības iela", "Juglas iela"]);
});

test("forgives a typo", () => {
  assert.deepEqual(names("centrltirgus"), ["Centrāltirgus"]);
});

test("returns nothing for a blank query or an unknown place", () => {
  assert.deepEqual(names("   "), []);
  assert.deepEqual(names("Vecmīlgrāvis"), []);
});

test("never returns more than the limit", () => {
  assert.equal(names("a", 1).length <= 1, true);
  assert.deepEqual(names("jugla", 0), []);
});

test("finds every stop by its own name first", () => {
  for (const g of groups) assert.deepEqual(names(g.name, 3).slice(0, 1), [g.name]);
});
