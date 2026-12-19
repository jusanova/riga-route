// Tests for web/departures.js; the `upcoming` cases are the same as in
// test/RigaRoute/DeparturesSpec.hs. Run: node --test web/departures.test.mjs

import assert from "node:assert/strict";
import { test } from "node:test";

import { addDays, formatTime, rigaClock, upcoming } from "./departures.js";

// The boards of stops C and A from DeparturesSpec, joined.
const rows = [
  [90600, "bus1", "Alfa", "daily"],  // 25:10, after midnight
  [28200, "bus2", "Celms", "daily"], // 07:50
  [28800, "bus1", "Celms", "daily"], // 08:00
];
const clock = (now) => ({ today: "2026-12-19", yesterday: "2026-12-18", now });

test("shows yesterday's trips that run past midnight", () => {
  const calendar = { "2026-12-18": ["daily"] };
  assert.deepEqual(upcoming(rows, calendar, clock(0)).map((d) => d.at), [4200]);
});

test("skips what has already left", () => {
  const calendar = { "2026-12-19": ["daily"] };
  assert.deepEqual(upcoming(rows, calendar, clock(8 * 3600)).map((d) => d.at), [28800, 90600]);
});

test("skips services that do not run, and days not in the calendar", () => {
  assert.deepEqual(upcoming(rows, {}, clock(0)), []);
});

test("rigaClock uses Riga time, not the visitor's", () => {
  // 22:30 UTC on 18 December is 00:30 on 19 December in Riga (UTC+2)
  assert.deepEqual(rigaClock(new Date("2026-12-18T22:30:00Z")),
    { today: "2026-12-19", yesterday: "2026-12-18", now: 1800 });
  // summer time: UTC+3
  assert.equal(rigaClock(new Date("2026-07-01T09:00:00Z")).now, 12 * 3600);
});

test("addDays crosses months and years", () => {
  assert.equal(addDays("2027-01-01", -1), "2026-12-31");
  assert.equal(addDays("2026-02-28", 1), "2026-03-01");
});

test("formatTime wraps past midnight", () => {
  assert.equal(formatTime(28800), "08:00");
  assert.equal(formatTime(90600), "01:10");
});
