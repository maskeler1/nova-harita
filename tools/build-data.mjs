// Builds the game's data files for nova-harita (Godot) from:
//  - old NOVA's 167-country world data (economy, population, army)
//  - world-atlas 50m (Natural Earth) country shapes
//  - world-countries (currency code/symbol, numeric ISO)
// Output: data/countries.json, data/shapes.json, flags/*.png
import fs from 'fs';
import path from 'path';
import vm from 'vm';
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const d3 = { ...require('d3-geo'), ...require('d3-geo-projection') };
const tc = require('topojson-client');
const ts = require('topojson-simplify');
import earcutMod, { flatten as earcutFlatten } from 'earcut';
const earcut = earcutMod;
const pc = require('polygon-clipping').default || require('polygon-clipping');
const polylabel = require('polylabel').default || require('polylabel');
const wc = require('world-countries');
const { Resvg } = require('@resvg/resvg-js');

const [, , OLD_WORLD, OUT] = process.argv;
fs.mkdirSync(path.join(OUT, 'data'), { recursive: true });
fs.mkdirSync(path.join(OUT, 'flags'), { recursive: true });

// ---- old NOVA countries ----
const ctx = { globalThis: {}, window: {} };
ctx.globalThis = ctx; ctx.window = ctx;
vm.runInNewContext(fs.readFileSync(OLD_WORLD, 'utf8'), ctx);
const OLD = ctx.YeniUfuklarData.world.COUNTRIES;
console.log('old countries', OLD.length);

// ---- shapes ----
let topo = JSON.parse(fs.readFileSync(require.resolve('world-atlas/countries-50m.json')));
topo = ts.presimplify(topo);
topo = ts.simplify(topo, 0.0006); // spherical area threshold (steradians-ish)
const feats = tc.feature(topo, topo.objects.countries).features.filter(f => f.properties.name !== 'Antarctica');
const numToIso3 = Object.fromEntries(wc.map(c => [c.ccn3, c.cca3]));
const byIso3 = {};
for (const f of feats) { const iso = numToIso3[f.id]; if (iso) (byIso3[iso] ||= []).push(f); }

const W = 4000;
const proj = d3.geoMiller().rotate([0, 0]).scale(W / (2 * Math.PI)).translate([W / 2, 0]);
const yTop = proj([0, 84])[1], yBot = proj([0, -58])[1];
const H = Math.round(yBot - yTop);
const P = ll => { const p = proj(ll); return [+(p[0]).toFixed(1), +(p[1] - yTop).toFixed(1)]; };

// Crimea goes with Ukraine in this game's map
function crimeaFix(geoms) {
  const box = [[[32.2, 44.3], [36.65, 44.3], [36.65, 46.25], [32.2, 46.25], [32.2, 44.3]]];
  const ru = geoms.RUS, ua = geoms.UKR;
  const cr = pc.intersection(ru, box);
  if (!cr.length) return;
  geoms.RUS = pc.difference(ru, box);
  geoms.UKR = pc.union(ua, cr);
  // French Guiana is its own country in NOVA's 167-country list
  const gbox = [[[-54.7, 1.9], [-51.4, 1.9], [-51.4, 6.0], [-54.7, 6.0], [-54.7, 1.9]]];
  const gu = pc.intersection(geoms.FRA, gbox);
  if (gu.length) { geoms.GUF = gu; geoms.FRA = pc.difference(geoms.FRA, gbox); }
}
function toMulti(f) { const g = f.geometry; return g.type === 'Polygon' ? [g.coordinates] : g.coordinates; }

const geomsLL = {};
for (const [iso, fs_] of Object.entries(byIso3)) geomsLL[iso] = fs_.flatMap(toMulti);
crimeaFix(geomsLL);

function areaOf(ring) { let a = 0; for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) a += (ring[j][0] - ring[i][0]) * (ring[j][1] + ring[i][1]); return a / 2; }
function projectMulti(multi) {
  const out = [];
  for (const poly of multi) {
    // project ring by ring; skip rings that fall off the map
    const rings = poly.map(r => r.map(P)).filter(r => r.length >= 4);
    if (!rings.length) continue;
    // drop tiny islands (in projected px²)
    if (Math.abs(areaOf(rings[0])) < 0.6) continue;
    out.push(rings);
  }
  return out;
}
function triangulate(multi) {
  const verts = [], idx = [];
  for (const poly of multi) {
    const data = earcutFlatten(poly);
    const t = earcut(data.vertices, data.holes, 2);
    const base = verts.length / 2;
    for (const v of data.vertices) verts.push(+v.toFixed(1));
    for (const i of t) idx.push(i + base);
  }
  return { v: verts, i: idx };
}

const oldByIso = Object.fromEntries(OLD.map(c => [c.id, c]));
const game = [];
const shapes = {};
const extraLand = [];
for (const [iso, multiLL] of Object.entries(geomsLL)) {
  const multi = projectMulti(multiLL);
  if (!multi.length) continue;
  const tri = triangulate(multi);
  const rings = multi.flatMap(p => p.map(r => r.flat()));
  if (oldByIso[iso]) shapes[iso] = { tri, rings };
  else extraLand.push({ iso, tri, rings });
}

// ---- adjacency: land borders from topology + sea links by distance ----
const geomsTopo = topo.objects.countries.geometries;
const nb = tc.neighbors(geomsTopo);
const land = {};
geomsTopo.forEach((g, i) => {
  const a = numToIso3[g.id]; if (!a || !oldByIso[a]) return;
  for (const j of nb[i]) { const b = numToIso3[geomsTopo[j].id]; if (b && b !== a && oldByIso[b]) (land[a] ||= new Set()).add(b); }
});
// Crimea move adds no new land neighbours (UKR-RUS already border)
// French Guiana split from France: its land borders are Brazil and Suriname
land.GUF = new Set(['BRA', 'SUR']);
for (const x of ['BRA', 'SUR']) { land[x]?.delete('FRA'); (land[x] ||= new Set()).add('GUF'); }
land.FRA?.delete('BRA'); land.FRA?.delete('SUR');

// sample points per country (lon/lat) for sea links
const R = 6371;
function hav(a, b) { const t = Math.PI / 180; const dl = (b[1] - a[1]) * t, dg = (b[0] - a[0]) * t; const h = Math.sin(dl / 2) ** 2 + Math.cos(a[1] * t) * Math.cos(b[1] * t) * Math.sin(dg / 2) ** 2; return 2 * R * Math.asin(Math.sqrt(h)); }
const samples = {};
for (const iso of Object.keys(shapes)) {
  const pts = [];
  for (const poly of geomsLL[iso]) for (const r of poly) { const step = Math.max(1, Math.floor(r.length / 60)); for (let k = 0; k < r.length; k += step) pts.push(r[k]); }
  samples[iso] = pts;
}
const SEA_KM = 380;
const grid = new Map();
const cell = 4;
for (const [iso, pts] of Object.entries(samples)) for (const p of pts) { const k = `${Math.floor(p[0] / cell)},${Math.floor(p[1] / cell)}`; if (!grid.has(k)) grid.set(k, []); grid.get(k).push([iso, p]); }
const sea = {};
for (const [iso, pts] of Object.entries(samples)) {
  const found = new Set();
  for (const p of pts) {
    const cx = Math.floor(p[0] / cell), cy = Math.floor(p[1] / cell);
    for (let dx = -2; dx <= 2; dx++) for (let dy = -2; dy <= 2; dy++) {
      const arr = grid.get(`${cx + dx},${cy + dy}`); if (!arr) continue;
      for (const [o, q] of arr) { if (o === iso || found.has(o) || land[iso]?.has(o) || oldByIso[o].landlocked || oldByIso[iso].landlocked) continue; if (hav(p, q) < SEA_KM) found.add(o); }
    }
  }
  sea[iso] = found;
}
// countries with no link at all get their two nearest coastal countries
function minDist(a, b) { let m = 1e9; for (const p of samples[a]) for (const q of samples[b]) { const d = hav(p, q); if (d < m) m = d; } return m; }
for (const iso of Object.keys(samples)) {
  if ((land[iso]?.size || 0) + sea[iso].size > 0) continue;
  const ds = Object.keys(samples).filter(o => o !== iso && !oldByIso[o].landlocked).map(o => [o, minDist(iso, o)]).sort((x, y) => x[1] - y[1]).slice(0, 2);
  for (const [o] of ds) { sea[iso].add(o); sea[o].add(iso); }
}
// make sea links symmetric
for (const [a, set] of Object.entries(sea)) for (const b of set) sea[b].add(a);

// ---- countries ----
const wcBy = Object.fromEntries(wc.map(c => [c.cca3, c]));
const SYMBOL_FIX = { TRY: '₺', USD: '$', EUR: '€', GBP: '£', JPY: '¥', INR: '₹', CNY: '¥', RUB: '₽', KRW: '₩', BRL: 'R$', GEL: '₾' };
for (const iso of Object.keys(shapes)) {
  const o = oldByIso[iso];
  const w = wcBy[iso];
  const curCode = w ? Object.keys(w.currencies || {})[0] : 'USD';
  const cur = (w && w.currencies && w.currencies[curCode]) || { symbol: '$', name: 'US dollar' };
  // label position: polylabel of the biggest polygon (projected)
  const multi = projectMulti(geomsLL[iso]);
  let best = multi[0], ba = 0; for (const p of multi) { const a = Math.abs(areaOf(p[0])); if (a > ba) { ba = a; best = p; } }
  const lab = polylabel(best, 0.5);
  let minx = 1e9, miny = 1e9, maxx = -1e9, maxy = -1e9;
  for (const p of multi) for (const [x, y] of p[0]) { minx = Math.min(minx, x); miny = Math.min(miny, y); maxx = Math.max(maxx, x); maxy = Math.max(maxy, y); }
  const cap = o.latlng ? P([o.latlng[1], o.latlng[0]]) : [lab[0], lab[1]];
  game.push({
    id: iso,
    name: o.nameTR || o.name,
    capital: o.capital || '',
    population: o.population || 0,
    area: o.area || 0,
    gdp: Math.round(o.gdp || 0),
    gdppc: Math.round(o.gdpPerCapita || 0),
    troops: Math.round(o.military?.active || 0),
    currency: { code: curCode, symbol: SYMBOL_FIX[curCode] || cur.symbol || curCode, name: cur.name },
    land: [...(land[iso] || [])].sort(),
    sea: [...(sea[iso] || [])].sort(),
    label: [+lab[0].toFixed(1), +lab[1].toFixed(1)],
    labelSize: +Math.sqrt(ba).toFixed(1),
    bbox: [minx, miny, maxx, maxy].map(v => +v.toFixed(1)),
  });
}
game.sort((a, b) => b.gdp - a.gdp);
const missing = OLD.filter(c => !shapes[c.id]).map(c => c.id);
console.log('game countries', game.length, 'missing shapes', missing);

fs.writeFileSync(path.join(OUT, 'data/countries.json'), JSON.stringify({ map: { width: W, height: H }, countries: game }));
fs.writeFileSync(path.join(OUT, 'data/shapes.json'), JSON.stringify({ countries: shapes, extra: extraLand }));
console.log('shapes MB', (fs.statSync(path.join(OUT, 'data/shapes.json')).size / 1e6).toFixed(2));

// ---- flags ----
const FL = path.dirname(require.resolve('flag-icons/package.json')) + '/flags/4x3/';
let nf = 0;
for (const c of game) {
  const a2 = wcBy[c.id]?.cca2?.toLowerCase();
  const f = a2 && FL + a2 + '.svg';
  if (!f || !fs.existsSync(f)) { console.log('no flag', c.id); continue; }
  const png = new Resvg(fs.readFileSync(f), { fitTo: { mode: 'width', value: 96 } }).render().asPng();
  fs.writeFileSync(path.join(OUT, 'flags', c.id + '.png'), png); nf++;
}
console.log('flags', nf);
