// Picks each country's capital and up to two other big cities, projected onto the game map.
// Source: SimpleMaps World Cities Basic (CC BY 4.0), from the world-cities-json package.
// Usage: node tools/build-cities.mjs <path to world-cities json> (writes data/cities.json)
import fs from 'fs';
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const d3 = { ...require('d3-geo'), ...require('d3-geo-projection') };

const SRC = process.argv[2];
const ROOT = process.argv[3] || '.';
const rows = JSON.parse(fs.readFileSync(SRC, 'utf8'));
const countries = JSON.parse(fs.readFileSync(ROOT + '/data/countries.json', 'utf8')).countries;
const shapes = JSON.parse(fs.readFileSync(ROOT + '/data/shapes.json', 'utf8')).countries;

const W = 4000;
const proj = d3.geoMiller().rotate([0, 0]).scale(W / (2 * Math.PI)).translate([W / 2, 0]);
const yTop = proj([0, 84])[1];
const P = (lng, lat) => { const p = proj([lng, lat]); return [+(p[0]).toFixed(1), +(p[1] - yTop).toFixed(1)]; };

function inside(id, [x, y]) {
  let ins = false;
  for (const flat of shapes[id].rings) {
    for (let i = 0, j = flat.length / 2 - 1; i < flat.length / 2; j = i++) {
      const xi = flat[i * 2], yi = flat[i * 2 + 1], xj = flat[j * 2], yj = flat[j * 2 + 1];
      if ((yi > y) !== (yj > y) && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) ins = !ins;
    }
  }
  return ins;
}

// Turkish names for cities that have a well-known one
const TR = {
  Istanbul: 'İstanbul', Izmir: 'İzmir', Moscow: 'Moskova', 'Saint Petersburg': 'St. Petersburg', Athens: 'Atina', Vienna: 'Viyana',
  Warsaw: 'Varşova', Rome: 'Roma', Milan: 'Milano', Naples: 'Napoli', Tbilisi: 'Tiflis', Cairo: 'Kahire', Alexandria: 'İskenderiye',
  Beijing: 'Pekin', Tehran: 'Tahran', Baghdad: 'Bağdat', Damascus: 'Şam', Aleppo: 'Halep', Jerusalem: 'Kudüs', London: 'Londra',
  Brussels: 'Brüksel', Lisbon: 'Lizbon', Belgrade: 'Belgrad', Bucharest: 'Bükreş', Kyiv: 'Kiev', Sofia: 'Sofya', Prague: 'Prag',
  Budapest: 'Budapeşte', Copenhagen: 'Kopenhag', Riyadh: 'Riyad', Jeddah: 'Cidde', Mecca: 'Mekke', Baku: 'Bakü', Yerevan: 'Erivan',
  Munich: 'Münih', Cologne: 'Köln', Geneva: 'Cenevre', Algiers: 'Cezayir', Tripoli: 'Trablus', Beirut: 'Beyrut', 'New Delhi': 'Yeni Delhi',
  Seoul: 'Seul', 'Mexico City': 'Meksiko', Nicosia: 'Lefkoşa', Thessaloníki: 'Selanik', Skopje: 'Üsküp', Tirana: 'Tiran',
  Kabul: 'Kâbil', Basra: 'Basra', Mosul: 'Musul', Tashkent: 'Taşkent', Ashgabat: 'Aşkabat', Bishkek: 'Bişkek', Dushanbe: 'Duşanbe',
  Chisinau: 'Kişinev', Chișinău: 'Kişinev', Vilnius: 'Vilnius', Bern: 'Bern', Hamburg: 'Hamburg', Kharkiv: 'Harkov', Odesa: 'Odessa',
  Minsk: 'Minsk', Kazan: 'Kazan', Sarajevo: 'Saraybosna', Hanoi: 'Hanoi', Bangkok: 'Bangkok', Jakarta: 'Cakarta', Manila: 'Manila',
};

const out = {};
let caps = 0;
for (const c of countries) {
  const mine = rows.filter(r => r.iso3 === c.id).map(r => ({ name: r.city, pop: +r.population || 0, cap: r.capital === 'primary', p: P(+r.lng, +r.lat) }))
    .filter(r => r.cap || inside(c.id, r.p));
  mine.sort((a, b) => (b.cap - a.cap) || (b.pop - a.pop));
  const pick = [];
  for (const r of mine) {
    if (pick.length >= 3) break;
    if (!r.cap && r.pop < 300000) continue;
    if (pick.some(q => Math.hypot(q.p[0] - r.p[0], q.p[1] - r.p[1]) < 18)) continue;
    pick.push(r);
  }
  if (pick.length && pick[0].cap) caps++;
  out[c.id] = pick.map(r => [TR[r.name] || r.name, r.p[0], r.p[1], r.cap ? 1 : 0]);
}
fs.writeFileSync(ROOT + '/data/cities.json', JSON.stringify(out));
console.log('countries', countries.length, 'with capital', caps, 'without', countries.filter(c => !(out[c.id][0] || [])[3]).map(c => c.id).join(' '));
