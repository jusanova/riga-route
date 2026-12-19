// Departures for the web page. The Haskell code (RigaRoute.Departures and
// RigaRoute.Calendar) already built each stop's board and the list of
// services per day; this module only picks what is still to come today.
// `upcoming` is a port of the Haskell function of the same name; keep the
// two in step: web/departures.test.mjs checks the same cases as
// DeparturesSpec.hs.

const DAY = 86400;

/**
 * The date and time in Riga, whatever the visitor's time zone.
 * Returns { today: "YYYY-MM-DD", yesterday: "YYYY-MM-DD", now: seconds since midnight }.
 */
export function rigaClock(date = new Date()) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-GB", {
      timeZone: "Europe/Riga",
      year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23",
    }).formatToParts(date).map((p) => [p.type, p.value]),
  );
  const today = `${parts.year}-${parts.month}-${parts.day}`;
  return {
    today,
    yesterday: addDays(today, -1),
    now: Number(parts.hour) * 3600 + Number(parts.minute) * 60 + Number(parts.second),
  };
}

/** Adds days to an ISO date ("YYYY-MM-DD"). */
export function addDays(iso, days) {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/**
 * The departures still to come.
 *
 * rows: a stop's board, [seconds, routeId, headsign, serviceId] each;
 * calendar: { "YYYY-MM-DD": [serviceId, ...] };
 * clock: { today, yesterday, now } as from rigaClock.
 *
 * Returns { at, route, headsign } objects (at = seconds since midnight
 * today), earliest first. A trip of yesterday's service that runs past
 * midnight (e.g. at 25:10) counts as leaving today at 01:10.
 */
export function upcoming(rows, calendar, clock) {
  const result = [];
  const leaving = (shift, day) => {
    const services = new Set(calendar[day] ?? []);
    for (const [seconds, route, headsign, service] of rows) {
      const at = seconds - shift;
      if (services.has(service) && at >= clock.now) result.push({ at, route, headsign });
    }
  };
  leaving(0, clock.today);
  leaving(DAY, clock.yesterday);
  return result.sort((a, b) => a.at - b.at);
}

/** "HH:MM" for seconds since midnight; 25:10 shows as 01:10. */
export function formatTime(seconds) {
  const h = Math.floor(seconds / 3600) % 24;
  const m = Math.floor(seconds / 60) % 60;
  return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}`;
}
