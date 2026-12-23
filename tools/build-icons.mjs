// Renders the UI icons (white strokes, tinted in Godot) to icons/*.png
import fs from 'fs';
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const { Resvg } = require('@resvg/resvg-js');
const OUT = process.argv[2];
const IC = {
  sword: '<path d="M14.5 3H21v6.5L10 20.5l-2.5-.5L7 17.5z"/><path d="M5 15l4 4M3 21l3-3M13 6l5 5"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  hand: '<path d="M2 12l4-4 4 2 3-2 5 2 4 3-4 4-3 3-7-1-6-7z"/><path d="M8 14l3 3M10.5 11.5l3 3"/>',
  coin: '<circle cx="12" cy="12" r="8.5"/><path d="M9.5 9.5h4a2 2 0 0 1 0 4h-4M9.5 13.5h5a2 2 0 0 1 0 4h-5M11 7v12"/>',
  shield: '<path d="M12 3l8 3v6c0 4.8-3.4 7.8-8 9c-4.6-1.2-8-4.2-8-9V6z"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c3.2 3.6 3.2 14.4 0 18c-3.2-3.6-3.2-14.4 0-18z"/>',
  pause: '<path d="M9 6v12M15 6v12"/>',
  play: '<path d="M8 5l11 7-11 7z"/>',
  menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
  x: '<path d="M6 6l12 12M18 6L6 18"/>',
  dove: '<path d="M3 13c5 0 7-4 7-8 3 2 4 5 4 7l7-2-4 5c-1 3-4 5-8 5H5"/>',
  flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
  crown: '<path d="M3 8l4.5 4L12 5l4.5 7L21 8l-2 10H5z"/>',
  calendar: '<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M4 10h16M9 3v4M15 3v4"/>',
  alert: '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17v.5"/>',
  up: '<path d="M3 17l6-6 4 4 8-8"/><path d="M15 7h6v6"/>',
  fire: '<path d="M12 3c1 4 5 5.5 5 10.5a5 5 0 0 1-10 0c0-2.5 1.5-4 2.5-5 .3 2 1.2 3 2.5 3.5C11 9 11 6 12 3z"/>',
  fort: '<path d="M4 21V9h3v3h3V9h4v3h3V9h3v12z"/><path d="M10 21v-4h4v4"/>',
  coins: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7v10M9.5 9.5h4a1.8 1.8 0 0 1 0 3.5h-3a1.8 1.8 0 0 0 0 3.5h4"/>',
};
for (const [k, d] of Object.entries(IC)) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
  fs.writeFileSync(`${OUT}/${k}.png`, new Resvg(svg, { fitTo: { mode: 'width', value: 64 } }).render().asPng());
}
console.log(Object.keys(IC).length, 'icons');
