// Writes the job list for render.gd: node tools/heroine/views.mjs <output folder>
import fs from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const out = path.resolve(process.argv[2]).replaceAll('\\', '/');
fs.mkdirSync(out, { recursive: true });
const jobs = [];
const add = (name, w, h, set) => jobs.push({ out: `${out}/${name}.png`, w, h, set });

// Every full view: one camera, one scale (760 px per metre).
const SCALE = 760;
const body = (name, yaw, pitch = 0, h = 1440, look = [0, 0.9, 0]) =>
	add(name, 640, h, { yaw, pitch, look, span: h / 2 / SCALE });
body('front', 0);
body('front34', 0.72);
body('left', Math.PI / 2);
body('back', Math.PI);
body('back34', 2.42);
body('right', -Math.PI / 2);
body('top', 0, 1.5607, 560, [0.02, 0.9, 0]);
body('bottom', 0, -1.5607, 560, [0.02, 0.9, 0]);

const face = (name, yaw, pitch = 0) => add(name, 740, 880, { yaw, pitch, look: [0, 1.648, -0.01], span: 0.158 });
face('face_front', 0);
face('face_34', 0.7);
face('face_left', Math.PI / 2);
face('face_right34', -0.7);
face('face_low', 0.35, -0.45);
face('face_high', -0.35, 0.5);
face('face_back', Math.PI);

export const EXPRESSIONS = {
	neutral: {},
	wary: { brow_in: -0.35, brow_out: 0.1, frown: 0.3, lid_up: -0.22, lid_low: -0.3, corners: -0.25, gaze: [0.55, 0] },
	tired: { brow_in: 0.25, brow_out: -0.35, lid_up: -0.5, lid_low: 0.05, corners: -0.4, gaze: [0, -0.25] },
	pain: { brow_in: 0.35, brow_out: -0.6, frown: 1, lid_up: -0.62, lid_low: -0.55, corners: -0.7, mouth_open: 0.45, mouth_wide: 0.8 },
	fear: { brow_in: 1, brow_out: 0.45, lid_up: 0.38, lid_low: 0.15, corners: -0.5, mouth_open: 0.65 },
	grief: { brow_in: 1.1, brow_out: -0.4, frown: 0.35, lid_up: -0.32, lid_low: -0.1, corners: -1, gaze: [0, -0.35], tears: 1 },
	anger: { brow_in: -1, brow_out: 0.35, frown: 1, lid_up: -0.12, lid_low: -0.35, corners: -0.95, mouth_open: 0.25, mouth_wide: 0.4 },
	contempt: { brow_in: -0.3, brow_out: 0.5, lid_up: -0.38, lid_low: -0.2, corners: -0.35, corner_skew: 0.75, gaze: [0, -0.1] },
	amusement: { brow_in: 0.1, brow_out: 0.6, lid_up: -0.18, lid_low: -0.35, corners: 0.45, corner_skew: 0.4, gaze: [0.35, 0] },
	tenderness: { brow_in: 0.5, brow_out: 0.05, lid_up: -0.22, lid_low: -0.2, corners: 0.6, gaze: [0, -0.15] },
	dissociation: { brow_in: 0.15, brow_out: 0.1, lid_up: 0.06, lid_low: 0.1, corners: -0.25, gaze: [-0.25, 0.3], mouth_open: 0.12 },
	resolve: { brow_in: -0.6, brow_out: 0.15, frown: 0.5, lid_up: -0.05, lid_low: -0.18, corners: -0.1, mouth_wide: 0.35 },
};
for (const [name, set] of Object.entries(EXPRESSIONS)) {
	add(`mood_${name}`, 600, 640, { yaw: 0.22, look: [0, 1.65, 0], span: 0.132, ...set });
}

const detail = (name, only, look, span, yaw = 0, pitch = 0, w = 900, h = 900) => add(`item_${name}`, w, h, { only, look, span, yaw, pitch });
detail('coat_front', 1, [0, 0.89, 0], 0.68, 0.45, 0, 900, 1300);
detail('coat_back', 1, [0, 0.89, 0], 0.68, 2.6, 0, 900, 1300);
detail('under', 6, [0.03, 0.89, 0], 0.95, 0.45, 0, 900, 1300);
detail('boots', 2, [0, 0.21, 0.03], 0.27, 0.8, 0.2);
detail('soles', 2, [0, 0.19, 0.03], 0.3, 2.7, -0.75);
detail('glove', 3, [0.35, 0.945, 0.02], 0.15, 0.95, 0);
detail('lantern', 4, [0.318, 0.737, 0.026], 0.165, 0.6, 0.15);
detail('belts', 5, [0, 1.16, 0], 0.36, 0.3, 0.05);
detail('book', 7, [-0.205, 0.905, 0.05], 0.115, -1.25, 0.12);
detail('knife', 8, [0.166, 0.957, 0.12], 0.145, 0.7, 0.05);
detail('names', 0, [0.15, 0.62, 0.2], 0.17, 0.35, 0);
fs.writeFileSync(`${out}/jobs.json`, JSON.stringify(jobs));
