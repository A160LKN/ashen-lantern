// Writes the render jobs for the dialogue portraits: node tools/heroine/portraits.mjs <work folder>
// Then: render.gd -- <work>/portraits.json. The pictures go straight to art/portraits.
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
const target = path.resolve('art/portraits').replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
fs.mkdirSync(target, { recursive: true });
const shared = { portrait: 1, yaw: -0.44, pitch: 0.03, look: [0.012, 1.574, 0], span: 0.185 };
const moods = {
	// The lamp hangs at her side: half of the face is read, half is guessed.
	calm: {
		tilt: [0.02, -0.12, 0.03], lamp: [0.24, 1.53, 0.44], lamp_soft: 0.45,
		lid_up: -0.12, lid_low: -0.05, corners: 0.12, brow_in: 0.45, brow_out: 0.3, gaze: [-0.35, 0],
	},
	// The lamp is thrust forward from below; she pulls back and the shadows climb.
	fear: {
		tilt: [-0.14, 0.2, -0.05], lamp: [0.12, 1.39, 0.4], lamp_soft: 0.12,
		lid_up: 0.62, lid_low: 0.35, corners: -0.75, brow_in: 1.5, brow_out: 0.35, frown: 0.5, mouth_open: 0.75, mouth_wide: 0.5, gaze: [-0.75, 0.05], cheeks: -0.6,
	},
	// The lamp is high and close; the head leans, the cheeks lift, the lids fall.
	tenderness: {
		tilt: [0.13, -0.1, 0.2], lamp: [0.16, 1.62, 0.42], lamp_soft: 0.9,
		lid_up: -0.42, lid_low: -0.55, corners: 0.95, brow_in: 0.6, brow_out: -0.05, cheeks: 1.1, gaze: [-0.3, -0.35],
	},
};
const jobs = Object.entries(moods).map(([mood, set]) => ({
	out: `${target}/ishtra_${mood}.png`, w: 512, h: 640, transparent: true, set: { ...shared, ...set },
}));
fs.writeFileSync(`${out}/portraits.json`, JSON.stringify(jobs));
