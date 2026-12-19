// Page logic: search stops as you type; open a stop to see its next departures.

import { formatTime, rigaClock, upcoming } from "./departures.js";
import { CONTAINS, EXACT, PREFIX, WORD_PREFIX, groupStops, searchStops, typingErrors } from "./search.js";

const LIMIT = 15;          // search results shown
const BOARD_SIZE = 12;     // departures shown per stop
const REFRESH_MS = 30_000; // how often open boards update

const input = document.getElementById("query");
const status = document.getElementById("status");
const list = document.getElementById("results");
const source = document.getElementById("source");

const TYPE_NAMES = { tram: "Tram", bus: "Bus", trolleybus: "Trolleybus", other: "Route" };

let routes = {};
let calendar = {};
const boards = new Map(); // stop id -> Promise of departure rows

function qualityLabel(rank) {
  switch (rank) {
    case EXACT: return "exact";
    case PREFIX: return "starts with";
    case WORD_PREFIX: return "word starts with";
    case CONTAINS: return "contains";
    default: {
      const n = typingErrors(rank);
      return n === 1 ? "1 typo" : `${n} typos`;
    }
  }
}

function mapLink(stop) {
  const { lat, lon } = stop;
  return `https://www.openstreetmap.org/?mlat=${lat}&mlon=${lon}#map=18/${lat}/${lon}`;
}

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

async function loadJson(path) {
  const response = await fetch(path);
  if (!response.ok) throw new Error(`${path}: HTTP ${response.status}`);
  return response.json();
}

function board(stopId) {
  if (!boards.has(stopId)) {
    // a stop where nothing departs (e.g. only a terminus) has no file
    boards.set(stopId, loadJson(`departures/${encodeURIComponent(stopId)}.json`).catch(() => []));
  }
  return boards.get(stopId);
}

function routeBadge(routeId) {
  const r = routes[routeId];
  if (!r) return el("span", { className: "badge" }, routeId);
  const badge = el("span", { className: `badge ${r.type}`, title: `${TYPE_NAMES[r.type] ?? "Route"} ${r.name}: ${r.long}` },
    el("span", { className: "kind" }, TYPE_NAMES[r.type] ?? "Route"), ` ${r.name}`);
  if (r.color) {
    badge.style.background = `#${r.color}`;
    badge.style.color = readableOn(r.color);
  }
  return badge;
}

// Black or white, whichever is easier to read on the colour. The feed's own
// text colour is white everywhere, which is hard to read on bus yellow.
function readableOn(hex) {
  const [r, g, b] = [0, 2, 4].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  const luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  // contrast with black is (L + 0.05) / 0.05; with white 1.05 / (L + 0.05)
  return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) ? "#000000" : "#FFFFFF";
}

function minutesUntil(at, now) {
  const minutes = Math.floor((at - now) / 60);
  return minutes < 1 ? "now" : `${minutes} min`;
}

async function renderBoard(container, stops) {
  const rows = (await Promise.all(stops.map((s) => board(s.id)))).flat();
  const clock = rigaClock();
  if (!calendar[clock.today]) {
    container.replaceChildren(el("p", { className: "note" }, "The timetable data is out of date; departures are not shown."));
    return;
  }
  const next = upcoming(rows, calendar, clock).slice(0, BOARD_SIZE);
  if (next.length === 0) {
    container.replaceChildren(el("p", { className: "note" }, "No more departures today."));
    return;
  }
  container.replaceChildren(el("table", { className: "board" },
    el("tbody", {}, ...next.map((d) => el("tr", {},
      el("td", { className: "time" }, formatTime(d.at)),
      el("td", {}, routeBadge(d.route)),
      el("td", { className: "headsign" }, d.headsign),
      el("td", { className: "wait" }, minutesUntil(d.at, clock.now)))))));
}

function resultItem(m) {
  const boardBox = el("div", { className: "departures" }, el("p", { className: "note" }, "Loading departures…"));
  const maps = m.stops.map((s, i) =>
    el("a", { href: mapLink(s), target: "_blank", rel: "noopener", title: `Stop ${s.id} on the map` },
      m.stops.length > 1 ? `map ${i + 1}` : "map"));
  const details = el("details", {},
    el("summary", {},
      el("span", { className: "name" }, m.name),
      el("span", { className: "quality" }, qualityLabel(m.rank))),
    el("div", { className: "meta" },
      el("span", { className: "ids" }, `stop ${m.stops.map((s) => s.id).join(", ")}`),
      el("span", { className: "maps" }, ...maps)),
    boardBox);
  let timer = null;
  details.addEventListener("toggle", () => {
    clearInterval(timer);
    if (details.open) {
      renderBoard(boardBox, m.stops);
      timer = setInterval(() => {
        if (details.isConnected) renderBoard(boardBox, m.stops); else clearInterval(timer);
      }, REFRESH_MS);
    }
  });
  return el("li", {}, details);
}

function render(groups) {
  const query = input.value;
  list.replaceChildren();
  if (query.trim() === "") {
    status.textContent = `${groups.length} stop names loaded. Start typing.`;
    return;
  }
  const matches = searchStops(LIMIT, query, groups);
  status.textContent = matches.length === 0
    ? `No stops match “${query}”.`
    : `${matches.length === LIMIT ? `Top ${LIMIT}` : matches.length} result${matches.length === 1 ? "" : "s"}. Open one for departures.`;
  list.append(...matches.map(resultItem));
  // a single or exact match opens straight away
  if (matches.length === 1 || matches[0]?.rank === EXACT) list.querySelector("details").open = true;
}

async function main() {
  let groups;
  try {
    const [stops, routeData, calendarData] = await Promise.all(
      ["stops.json", "routes.json", "calendar.json"].map(loadJson));
    groups = groupStops(stops);
    routes = routeData;
    calendar = calendarData;
  } catch (err) {
    status.textContent = `Could not load the timetable (${err.message}).`;
    return;
  }
  loadJson("meta.json")
    .then((meta) => { source.textContent = `Data file: ${meta.source}, published ${meta.published.slice(0, 10)}.`; })
    .catch(() => {});

  input.disabled = false;
  input.focus();
  const params = new URLSearchParams(location.search);
  if (params.has("q")) input.value = params.get("q");

  input.addEventListener("input", () => {
    const url = new URL(location.href);
    if (input.value) url.searchParams.set("q", input.value); else url.searchParams.delete("q");
    history.replaceState(null, "", url);
    render(groups);
  });
  document.getElementById("search").addEventListener("submit", (e) => e.preventDefault());
  render(groups);
}

main();
