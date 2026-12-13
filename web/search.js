// Stop search for the web page: a direct port of src/RigaRoute/Search.hs.
//
// GitHub Pages only serves static files, so the Haskell code cannot run
// there; this module repeats the same rules in JavaScript. Keep the two in
// step: web/search.test.mjs checks the same cases as SearchSpec.hs.

const UNACCENT = {
  "ā": "a", "č": "c", "ē": "e", "ģ": "g", "ī": "i", "ķ": "k",
  "ļ": "l", "ņ": "n", "š": "s", "ū": "u", "ž": "z",
};

// Ranking, best first; the same order as the Haskell `Match` type.
export const EXACT = 0;
export const PREFIX = 1;
export const WORD_PREFIX = 2;
export const CONTAINS = 3;
const FUZZY = 4; // FUZZY + n = n typing errors

/** Lower case, no Latvian diacritics, punctuation as single spaces. */
export function normalize(text) {
  const chars = Array.from(text.toLowerCase(), (c) => {
    const base = UNACCENT[c] ?? c;
    return /[\p{L}\p{N}]/u.test(base) ? base : " ";
  });
  return chars.join("").split(/\s+/).filter(Boolean).join(" ");
}

/** Levenshtein distance, one table row at a time. */
export function editDistance(a, b) {
  const xs = Array.from(a);
  const ys = Array.from(b);
  let prev = Array.from({ length: ys.length + 1 }, (_, i) => i);
  for (let i = 0; i < xs.length; i++) {
    const row = [i + 1];
    for (let j = 0; j < ys.length; j++) {
      const cost = xs[i] === ys[j] ? 0 : 1;
      row.push(Math.min(row[j] + 1, prev[j + 1] + 1, prev[j] + cost));
    }
    prev = row;
  }
  return prev[ys.length];
}

function maxErrors(n) {
  if (n < 4) return 0;
  if (n < 8) return 1;
  return 2;
}

function take(text, n) {
  return Array.from(text).slice(0, n).join("");
}

/**
 * How well a normalised name matches a normalised query: a rank (lower is
 * better), or null when it does not match.
 */
export function matchName(query, name) {
  if (query === "") return null;
  if (query === name) return EXACT;
  if (name.startsWith(query)) return PREFIX;
  const words = name.split(" ").filter(Boolean);
  if (words.some((w) => w.startsWith(query))) return WORD_PREFIX;
  if (name.includes(query)) return CONTAINS;
  const qLen = Array.from(query).length;
  let errors = editDistance(query, name);
  for (const w of words) {
    errors = Math.min(errors, editDistance(query, w), editDistance(query, take(w, qLen)));
  }
  return errors <= maxErrors(qLen) ? FUZZY + errors : null;
}

/** Number of typing errors for a fuzzy rank, or 0 for the other ranks. */
export function typingErrors(rank) {
  return rank >= FUZZY ? rank - FUZZY : 0;
}

// Haskell compares Text by code point; so does this.
function compareText(a, b) {
  const xs = Array.from(a);
  const ys = Array.from(b);
  for (let i = 0; i < Math.min(xs.length, ys.length); i++) {
    const d = xs[i].codePointAt(0) - ys[i].codePointAt(0);
    if (d !== 0) return d;
  }
  return xs.length - ys.length;
}

/**
 * Groups stops by name once, so each search does not regroup them.
 * Each group is { name, key (normalised name), stops }.
 */
export function groupStops(stops) {
  const byName = new Map();
  for (const s of stops) {
    if (!byName.has(s.name)) byName.set(s.name, []);
    byName.get(s.name).push(s);
  }
  return [...byName].map(([name, group]) => ({ name, key: normalize(name), stops: group }));
}

/**
 * Searches grouped stops by name. Returns at most `limit` results
 * { rank, name, stops }, best first; a blank query returns none.
 */
export function searchStops(limit, query, groups) {
  const q = normalize(query);
  const results = [];
  for (const g of groups) {
    const rank = matchName(q, g.key);
    if (rank !== null) results.push({ rank, name: g.name, stops: g.stops });
  }
  results.sort((a, b) => a.rank - b.rank || compareText(a.name, b.name));
  return results.slice(0, Math.max(0, limit));
}
