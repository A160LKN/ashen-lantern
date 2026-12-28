// Writes the render jobs for the interface: node tools/art/interface.mjs <work folder>
// Then: render.gd -- <work>/interface.json. The pictures go straight to art/ui.
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
const target = path.resolve('art/ui').replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
fs.mkdirSync(target, { recursive: true });
const pieces = { sheet: [384, 256], thread: [64, 12], tag: [192, 44], needle: [36, 12], key: [36, 36] };
const jobs = Object.entries(pieces).map(([name, [w, h]], who) => ({
	out: `${target}/${name}.png`, w, h, transparent: true, shader: 'res://tools/art/interface.gdshader', set: { who, extent: [w, h] },
}));
fs.writeFileSync(`${out}/interface.json`, JSON.stringify(jobs));
