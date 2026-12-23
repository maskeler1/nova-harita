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
// Only the polygons near the cut go through polygon-clipping, which works on a flat
// lon/lat plane and would break shapes that wrap around the date line (Russia).
function nearBox(poly, box) {
  const [[x0, y0], [x1, , ], [, y1]] = [box[0][0], box[0][1], box[0][2]];
  return poly[0].some(([x, y]) => x >= x0 - 2 && x <= x1 + 2 && y >= y0 - 2 && y <= y1 + 2);
}
function unwrap(poly) {
  // a ring that jumps across the date line (179.9 -> -180) gets continuous longitudes (up to 190)
  return poly.map(r => {
    let wraps = false;
    for (let i = 1; i < r.length; i++) if (Math.abs(r[i][0] - r[i - 1][0]) > 180) wraps = true;
    return wraps ? r.map(([x, y]) => [x < 0 ? x + 360 : x, y]) : r;
  });
}
function moveArea(geoms, fromIso, toIso, box) {
  geoms[fromIso] = geoms[fromIso].map(unwrap);
  const near = geoms[fromIso].filter(p => nearBox(p, box));
  const far = geoms[fromIso].filter(p => !nearBox(p, box));
  const part = pc.intersection(near, box);
  if (!part.length) return;
  geoms[fromIso] = far.concat(pc.difference(near, box));
  if (toIso in geoms) {
    const tnear = geoms[toIso].filter(p => nearBox(p, box));
    const tfar = geoms[toIso].filter(p => !nearBox(p, box));
    geoms[toIso] = tfar.concat(pc.union(tnear, part));
  } else geoms[toIso] = part;
}
function crimeaFix(geoms) {
  // Crimea goes with Ukraine in this game's map
  moveArea(geoms, 'RUS', 'UKR', [[[32.2, 44.3], [36.65, 44.3], [36.65, 46.25], [32.2, 46.25], [32.2, 44.3]]]);
  // French Guiana is its own country in NOVA's 167-country list
  moveArea(geoms, 'FRA', 'GUF', [[[-54.7, 1.9], [-51.4, 1.9], [-51.4, 6.0], [-54.7, 6.0], [-54.7, 1.9]]]);
}
function toMulti(f) { const g = f.geometry; return g.type === 'Polygon' ? [g.coordinates] : g.coordinates; }

const geomsLL = {};
for (const [iso, fs_] of Object.entries(byIso3)) geomsLL[iso] = fs_.flatMap(toMulti);
crimeaFix(geomsLL);
// polygon-clipping returns rings in the opposite winding to d3; any polygon that
// d3 reads as bigger than half the globe is inside out, so turn it around
for (const iso of Object.keys(geomsLL)) {
  geomsLL[iso] = geomsLL[iso].map(poly => d3.geoArea({ type: 'Polygon', coordinates: poly }) > 2 * Math.PI ? poly.map(r => r.slice().reverse()) : poly);
}

function areaOf(ring) { let a = 0; for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) a += (ring[j][0] - ring[i][0]) * (ring[j][1] + ring[i][1]); return a / 2; }
// Projects a lon/lat multipolygon with d3 (which cuts shapes at the date line)
// and returns [[outer, hole, ...], ...] in map coordinates.
const gpath = d3.geoPath(proj);
function parsePath(d) {
  const rings = [];
  if (!d) return rings;
  for (const part of d.split('M').slice(1)) {
    const pts = part.replace(/Z/g, '').split('L').map(t => t.split(',').map(Number)).filter(p => p.length === 2 && !isNaN(p[0]));
    if (pts.length >= 3) rings.push(pts.map(([x, y]) => [+x.toFixed(1), +(y - yTop).toFixed(1)]));
  }
  return rings;
}
function inRing(pt, ring) {
  let c = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i], [xj, yj] = ring[j];
    if (((yi > pt[1]) !== (yj > pt[1])) && pt[0] < (xj - xi) * (pt[1] - yi) / (yj - yi) + xi) c = !c;
  }
  return c;
}
function projectMulti(multi) {
  const rings = parsePath(gpath({ type: 'MultiPolygon', coordinates: multi }));
  // d3 writes outer rings clockwise on screen (positive shoelace with y down here) and holes the other way
  const outers = [], holes = [];
  for (const r of rings) (areaOf(r) > 0 ? outers : holes).push(r);
  const polys = outers.filter(r => Math.abs(areaOf(r)) >= 0.6).map(r => [r]);
  for (const h of holes) {
    const owner = polys.find(p => inRing(h[0], p[0]));
    if (owner) owner.push(h);
  }
  return polys;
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
const SHORT = { USA: 'ABD', GBR: 'Birleşik Krallık', ARE: 'BAE', DOM: 'Dominik C.', COD: 'Kongo DC', COG: 'Kongo', CAF: 'Orta Afrika', SLB: 'Solomon Ad.', FLK: 'Falkland Ad.', ESH: 'Batı Sahra', ATF: 'Fransız Güney Ad.', GUF: 'Fransız Guyanası', PNG: 'Papua Yeni Gine', MKD: 'K. Makedonya', SAU: 'Suudi Arabistan' };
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
  // bbox: the main landmass (for the camera); hit: every part (for clicks)
  let minx = 1e9, miny = 1e9, maxx = -1e9, maxy = -1e9;
  for (const [x, y] of best[0]) { minx = Math.min(minx, x); miny = Math.min(miny, y); maxx = Math.max(maxx, x); maxy = Math.max(maxy, y); }
  let hx0 = 1e9, hy0 = 1e9, hx1 = -1e9, hy1 = -1e9;
  for (const p of multi) for (const [x, y] of p[0]) { hx0 = Math.min(hx0, x); hy0 = Math.min(hy0, y); hx1 = Math.max(hx1, x); hy1 = Math.max(hy1, y); }
  const cap = o.latlng ? P([o.latlng[1], o.latlng[0]]) : [lab[0], lab[1]];
  game.push({
    id: iso,
    name: o.nameTR || o.name,
    short: SHORT[iso] || o.nameTR || o.name,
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
    hit: [hx0, hy0, hx1, hy1].map(v => +v.toFixed(1)),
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
// self-check: outer ring orientation after projection
{
  const t = shapes.TUR.rings[0];
  let a = 0; for (let i = 0, j = t.length / 2 - 1; i < t.length / 2; j = i++) a += (t[j * 2] - t[i * 2]) * (t[j * 2 + 1] + t[i * 2 + 1]);
  console.log('TUR outer ring sign', Math.sign(a), 'rings', shapes.TUR.rings.length, 'RUS rings', shapes.RUS.rings.length, 'bbox RUS', game.find(c => c.id === 'RUS').bbox);
}
