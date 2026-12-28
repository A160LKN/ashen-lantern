// Writes the render jobs for the walking figures: node tools/art/figures.mjs <work folder>
// Then: render.gd -- <work>/figures.json, and pixelate.gd -- <work>/sheets.json
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
const FRAME = [64, 72];
const FACTOR = 8;
const PIXELS_PER_METRE = 31;
const DIRECTIONS = { down: 0, left: Math.PI / 2, right: -Math.PI / 2, up: Math.PI };
const jobs = [];
const sheets = [];

function frame(name, set, shader) {
	const files = {};
	for (const [pass, debug] of [['color', 0], ['normal', 2]]) {
		files[pass] = `${out}/${name}_${pass}.png`;
		jobs.push({
			out: files[pass], w: FRAME[0] * FACTOR, h: FRAME[1] * FACTOR, raw: true, shader,
			set: { pitch: 0.4, look: [0, 0.9, 0], span: FRAME[1] / 2 / PIXELS_PER_METRE, debug, ...set },
		});
	}
	return files;
}

const rows = Object.entries(DIRECTIONS).map(([direction, yaw]) => {
	const poses = [{}, { breath: 0.022 }];
	for (let i = 0; i < 8; i++) {
		const phase = (i / 8) * Math.PI * 2;
		poses.push({ stride: Math.sin(phase), foot_lift: Math.cos(phase), bob: 0.018 * Math.abs(Math.cos(phase)) });
	}
	return poses.map((pose, i) => frame(`ishtra_${direction}_${i}`, { yaw, ...pose }, 'res://tools/heroine/heroine.gdshader'));
});
sheets.push({ out: 'art/figures/ishtra', frame: FRAME, rows });
const only = process.argv.slice(3);
if (only.length > 0) {
	jobs.length = 0;
	sheets.length = 0;
}
for (const [who, name] of ['bram', 'pim', 'lars', 'vedan', 'oska', 'hald'].entries()) {
	if (only.length > 0 && !only.includes(name)) { continue; }
	const row = [0, 0.02].map((breath, i) => frame(`${name}_${i}`, { yaw: who === 1 ? 0.35 : -0.3, who, breath }, 'res://tools/art/folk.gdshader'));
	sheets.push({ out: `art/figures/${name}`, frame: FRAME, rows: [row] });
}
fs.writeFileSync(`${out}/figures.json`, JSON.stringify(jobs));
fs.writeFileSync(`${out}/sheets.json`, JSON.stringify(sheets));
