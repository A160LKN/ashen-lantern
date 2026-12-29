// Writes the render jobs for the well yard: node tools/art/well_yard.mjs <work folder>
// Then: render.gd -- <work>/yard.json, and pixelate.gd -- <work>/yard_sheets.json
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
const FACTOR = 4;
const TILE = 32;
const jobs = [];
const sheets = [];

function picture(name, target, who, origin, extent) {
	const files = {};
	const [w, h] = extent.map((side) => side * TILE);
	for (const [pass, debug] of [['color', 0], ['normal', 2]]) {
		files[pass] = `${out}/${name}_${pass}.png`;
		jobs.push({
			out: files[pass], w: w * FACTOR, h: h * FACTOR, raw: true, shader: 'res://tools/art/well_yard.gdshader',
			set: { who, origin, extent, debug },
		});
	}
	sheets.push({ out: target, frame: [w, h], rows: [[files]], opaque: who === 0 });
}

picture('yard', 'art/rooms/well_yard', 0, [0, 0], [20, 11]);
for (const [i, prop] of ['well', 'grate', 'rope', 'ladder'].entries()) {
	picture(prop, `art/props/${prop}`, i + 1, [6, 4], [4, 4]);
}
picture('flasks', 'art/props/flasks', 5, [7.5, 5.8], [1, 1]);
fs.writeFileSync(`${out}/yard.json`, JSON.stringify(jobs));
fs.writeFileSync(`${out}/yard_sheets.json`, JSON.stringify(sheets));
