// Writes the render jobs for the dialogue silhouettes: node tools/heroine/portraits.mjs <work folder> [who ...]
// Then: render.gd -- <work>/portraits.json. The pictures go straight to art/portraits.
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
const only = process.argv.slice(3);
const target = path.resolve('art/portraits').replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
fs.mkdirSync(target, { recursive: true });

// Written for the one on the left who looks right. The others are mirrored: lamp, turn and lean.
const moods = {
	calm: { tilt: [0, 0, 0], lamp_dir: [0.8, 0.2, 0.05], power: 1.1, spread: 0.3 },
	still: { tilt: [0.1, -0.12, 0], lamp_dir: [0.75, 0.35, -0.45], power: 0.8, spread: 0.1 },
	warm: { tilt: [0.1, 0.08, 0.17], lamp_dir: [0.62, 0.4, 0.45], power: 1.35, spread: 0.75 },
	wary: { tilt: [0.05, -0.42, -0.03], lamp_dir: [0.95, 0.05, -0.3], power: 1, spread: 0 },
	afraid: { tilt: [-0.2, -0.22, -0.1], lamp_dir: [0.4, -0.85, 0.3], power: 1.4, spread: 0.5, shrug: 0.05, flame: [1, 0.62, 0.3] },
	grief: { tilt: [0.46, 0.05, 0.08], lamp_dir: [0.15, 0.95, -0.15], power: 0.95, spread: 0.2, shrug: -0.02, flame: [0.9, 0.75, 0.55] },
	angry: { tilt: [0.16, 0.16, 0], lamp_dir: [0.75, -0.55, 0.35], power: 1.6, spread: 0.6, shrug: 0.02, flame: [1, 0.5, 0.24] },
	confused: { tilt: [-0.04, 0.05, -0.27], lamp_dir: [0.7, 0.45, 0.15], power: 1, spread: 0.3 },
	lost: { tilt: [-0.24, -0.3, 0.12], lamp_dir: [0.1, 0.95, -0.2], power: 0.8, spread: 0.1, flame: [0.8, 0.78, 0.72] },
};
const people = {
	ishtra: { moods: ['calm', 'warm', 'wary', 'afraid', 'grief', 'lost'], set: { portrait: 2, yaw: -0.62, pitch: 0.03, look: [0.02, 1.535, 0], span: 0.245 } },
	bram: { who: 0, moods: ['calm', 'still', 'warm', 'wary', 'afraid', 'grief', 'confused'], look: 1.55 },
	pim: { who: 1, moods: ['calm', 'still', 'wary', 'warm'], look: 1.06, span: 0.29 },
	lars: { who: 2, moods: ['calm', 'still', 'confused'], look: 1.43, span: 0.28 },
	vedan: { who: 3, moods: ['calm', 'still', 'warm'], look: 1.47, span: 0.31 },
	oska: { who: 4, moods: ['calm', 'still', 'warm', 'wary', 'afraid', 'angry', 'confused', 'grief'], look: 1.25, span: 0.265 },
	hald: { who: 5, moods: ['calm', 'still', 'wary', 'confused'], look: 1.56 },
};
const jobs = [];
for (const [name, person] of Object.entries(people)) {
	if (only.length > 0 && !only.includes(name)) { continue; }
	for (const mood of person.moods) {
		const job = { out: `${target}/${name}_${mood}.png`, w: 512, h: 640, transparent: true, set: { ...moods[mood], ...person.set } };
		if (name === 'ishtra') {
			delete job.set.shrug;
		} else {
			const { tilt: [nod, turn, lean], lamp_dir: [x, y, z] } = moods[mood];
			job.shader = 'res://tools/art/folk.gdshader';
			job.set = { ...moods[mood], bust: 1, who: person.who, yaw: 0.62, pitch: 0.03, look: [0, person.look, 0.02], span: person.span ?? 0.33, tilt: [nod, -turn, -lean], lamp_dir: [-x, y, z] };
		}
		jobs.push(job);
	}
}
const half = Math.ceil(jobs.length / 2);
fs.writeFileSync(`${out}/portraits.json`, JSON.stringify(jobs));
fs.writeFileSync(`${out}/portraits_a.json`, JSON.stringify(jobs.slice(0, half)));
fs.writeFileSync(`${out}/portraits_b.json`, JSON.stringify(jobs.slice(half)));
