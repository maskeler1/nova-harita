// Fetches exchange rates for every country's currency (local currency per 1 US dollar).
// Runs in GitHub Actions (see .github/workflows/fx.yml); the result is committed as data/fx.json.
// Sources:
//  - European Central Bank daily reference rates (about 30 currencies), converted through EUR.
//  - open.er-api.com daily rates (about 160 currencies) for the rest.
//  - World Bank "Official exchange rate" (PA.NUS.FCRF), most recent yearly value, if both miss.
import fs from 'fs';

const countries = JSON.parse(fs.readFileSync('data/countries.json', 'utf8')).countries;

async function get(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(url + ' ' + r.status);
  return r.text();
}

const ecbXml = await get('https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml');
const ecbDate = (ecbXml.match(/time=['"]([0-9-]+)['"]/) || [])[1];
const perEur = { EUR: 1 };
for (const m of ecbXml.matchAll(/currency=['"]([A-Z]{3})['"]\s+rate=['"]([0-9.]+)['"]/g)) perEur[m[1]] = parseFloat(m[2]);
const usdPerEur = perEur.USD;
const ecbPerUsd = Object.fromEntries(Object.entries(perEur).map(([k, v]) => [k, v / usdPerEur]));

let er = {};
let erDate = '';
try {
  const j = JSON.parse(await get('https://open.er-api.com/v6/latest/USD'));
  if (j.result === 'success') {
    er = j.rates;
    erDate = (j.time_last_update_utc || '').slice(5, 16);
  }
} catch (e) {
  console.log('er-api failed', e.message);
}

const wb = JSON.parse(await get('https://api.worldbank.org/v2/country/all/indicator/PA.NUS.FCRF?format=json&mrnev=1&per_page=400'));
const wbBy = {};
for (const row of wb[1] || []) if (row.value != null) wbBy[row.countryiso3code] = { perUsd: row.value, year: row.date };

const out = { sources: { ecb: 'ECB euro reference rates, ' + ecbDate, erApi: 'open.er-api.com, ' + erDate, worldBank: 'World Bank PA.NUS.FCRF, most recent year' }, byCountry: {} };
for (const c of countries) {
  const code = c.currency.code;
  if (code === 'USD') out.byCountry[c.id] = { perUsd: 1, src: 'usd' };
  else if (ecbPerUsd[code]) out.byCountry[c.id] = { perUsd: +ecbPerUsd[code].toPrecision(6), src: 'ecb ' + ecbDate };
  else if (er[code]) out.byCountry[c.id] = { perUsd: +er[code].toPrecision(6), src: 'erapi ' + erDate };
  else if (wbBy[c.id]) out.byCountry[c.id] = { perUsd: +wbBy[c.id].perUsd.toPrecision(6), src: 'worldbank ' + wbBy[c.id].year };
}
const missing = countries.filter(c => !out.byCountry[c.id]).map(c => c.id + ':' + c.currency.code);
out.missing = missing;
fs.mkdirSync('fx-out', { recursive: true });
fs.writeFileSync('fx-out/fx.json', JSON.stringify(out, null, 1));
console.log('rates', Object.keys(out.byCountry).length, 'missing', missing.join(' '));
