// Page logic: loads the exported stops and shows search results as you type.

import { CONTAINS, EXACT, PREFIX, WORD_PREFIX, groupStops, searchStops, typingErrors } from "./search.js";

const LIMIT = 15;

const input = document.getElementById("query");
const status = document.getElementById("status");
const list = document.getElementById("results");
const source = document.getElementById("source");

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
    : `${matches.length === LIMIT ? `Top ${LIMIT}` : matches.length} result${matches.length === 1 ? "" : "s"}`;
  for (const m of matches) {
    const sides = m.stops.map((s, i) =>
      el("a", { href: mapLink(s), target: "_blank", rel: "noopener", title: `Stop ${s.id} on the map` },
        m.stops.length > 1 ? `map ${i + 1}` : "map"));
    list.append(el("li", {},
      el("span", { className: "name" }, m.name),
      el("span", { className: "quality" }, qualityLabel(m.rank)),
      el("span", { className: "ids" }, `id ${m.stops.map((s) => s.id).join(", ")}`),
      el("span", { className: "maps" }, ...sides)));
  }
}

async function loadJson(path) {
  const response = await fetch(path);
  if (!response.ok) throw new Error(`${path}: HTTP ${response.status}`);
  return response.json();
}

async function main() {
  let groups;
  try {
    groups = groupStops(await loadJson("stops.json"));
  } catch (err) {
    status.textContent = `Could not load the stop list (${err.message}).`;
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
