#!/usr/bin/env node
// Runs the web app's own lesson pipeline (preprocess, segmentation, ONNX model,
// grading) on synthetic clips and saves inputs + outputs for the Swift checks.
//   node --experimental-strip-types --no-warnings --import ./scripts/src-alias.mjs swift/tools/make-fixtures.ts
import { writeFileSync } from "node:fs";
import { buildClip, countHandFrames, SIGN_GLOSSES } from "../../scripts/sign-fixtures.mjs";
import { POS_DIM } from "../../src/lib/asl-citizen.ts";
import { predictProbabilities } from "../../src/lib/asl-infer.ts";
import { landmarksToFeatures } from "../../src/lib/asl-preprocess.ts";
import { bestGrade, gradeProbabilities, gradeSentence } from "../../src/lib/sign-check.ts";
import { segmentSigns } from "../../src/lib/sign-segmentation.ts";

const FPS = 15;

async function run(name: string, clip: { packed: Float32Array; frames: number }, mode: "sign" | "sentence", targets: string[]) {
  const { packed, frames } = clip;
  const { segments } = segmentSigns(packed, frames, { fps: FPS });
  const pieces: number[][] = [];
  for (const segment of segments.slice(0, 24)) {
    const length = segment.end - segment.start;
    if (length < 8 || segment.handFrames < 4) continue;
    pieces.push(await predictProbabilities(landmarksToFeatures(packed.subarray(segment.start * POS_DIM, segment.end * POS_DIM), length)));
  }
  const features = landmarksToFeatures(packed, frames);
  const whole = await predictProbabilities(features);
  let grades;
  let passed;
  if (mode === "sign") {
    const grade = bestGrade([whole, ...pieces].map((p) => gradeProbabilities(p, targets[0])))!;
    grades = [grade];
    passed = grade.verdict !== "miss";
  } else {
    const result = gradeSentence(pieces.length ? pieces : [whole], targets);
    grades = result.grades;
    passed = result.passed;
  }
  let featureSum = 0;
  for (const v of features) featureSum += Math.abs(v);
  return {
    name,
    mode,
    targets,
    fps: FPS,
    frames,
    handFrames: countHandFrames(packed, frames),
    packed: Array.from(packed),
    featureAbsSum: featureSum,
    featureHead: Array.from(features.subarray(225, 241)),
    segments: segments.map((s) => [s.start, s.end, s.handFrames]),
    wholeProbs: whole,
    pieceProbs: pieces,
    grades: grades.map((g) => ({ target: g.target, verdict: g.verdict, targetProb: g.targetProb, rank: g.rank, guess: g.guess.gloss })),
    passed,
  };
}

const k = SIGN_GLOSSES.kangaroo;
const e = SIGN_GLOSSES.eggbeater;
const m = SIGN_GLOSSES.measure;
const sentence = buildClip([
  { hold: 8 }, { sign: "kangaroo", frames: 30 }, { hold: 10, jitter: 0.002 },
  { move: 4 }, { sign: "eggbeater", frames: 30 }, { hold: 10, jitter: 0.002 },
  { move: 4 }, { sign: "measure", frames: 30 }, { hold: 8 },
]);
const cases = [
  await run("single-kangaroo", buildClip([{ hold: 8 }, { sign: "kangaroo", frames: 30 }, { hold: 8 }]), "sign", [k]),
  await run("single-wrong-target", buildClip([{ hold: 8 }, { sign: "measure", frames: 30 }, { hold: 8 }]), "sign", ["HELLO"]),
  await run("sentence-in-order", sentence, "sentence", [k, e, m]),
  await run("sentence-reversed", sentence, "sentence", [m, e, k]),
  await run("exact-200", buildClip([{ sign: "eggbeater", frames: 200 }]), "sign", [e]),
];
const out = new URL("../Checks/fixtures.json", import.meta.url);
writeFileSync(out, JSON.stringify({ generatedBy: "swift/tools/make-fixtures.ts", cases }));
for (const c of cases) console.log(c.name, c.frames, "segments", c.segments.length, "passed", c.passed, c.grades.map((g) => `${g.target}:${g.verdict}:${g.targetProb.toFixed(3)}`).join(" "));
