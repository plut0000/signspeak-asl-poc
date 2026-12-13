#!/usr/bin/env node
// Lesson sign checks against a running app: npm run dev, then npm run verify:check-api
import { buildClip, countHandFrames, SIGN_GLOSSES } from "./sign-fixtures.mjs";

const BASE = process.env.SIGN_SPEAK_URL ?? "http://127.0.0.1:43127";

async function check({ clip, targets, mode = "sign", handFrames }) {
  const form = new FormData();
  form.append(
    "landmarks",
    new Blob([Buffer.from(clip.packed.buffer)], { type: "application/octet-stream" }),
    "landmarks.bin",
  );
  form.append("frames", String(clip.frames));
  form.append("poseFrames", String(clip.frames));
  form.append(
    "handFrames",
    String(handFrames ?? countHandFrames(clip.packed, clip.frames)),
  );
  form.append("durationMs", String(Math.round((clip.frames / 15) * 1000)));
  form.append("targets", targets.join(","));
  form.append("mode", mode);
  const response = await fetch(`${BASE}/api/check-sign`, { method: "POST", body: form });
  return { http: response.status, body: await response.json() };
}

function assert(condition, message, detail) {
  if (!condition) {
    console.error("FAIL:", message, JSON.stringify(detail, null, 2));
    process.exit(1);
  }
}

const one = buildClip([{ hold: 8 }, { sign: "kangaroo", frames: 30 }, { hold: 8 }]);
const right = await check({ clip: one, targets: [SIGN_GLOSSES.kangaroo] });
assert(
  right.body.status === "graded" && right.body.grade.verdict !== "miss",
  "the signed target should pass",
  right,
);
const wrong = await check({ clip: one, targets: ["HELLO"] });
assert(
  wrong.body.status === "graded" && wrong.body.grade.verdict === "miss",
  "a different target should miss",
  wrong,
);

const pause = [{ hold: 10, jitter: 0.001 }, { move: 4 }];
const three = buildClip([
  { hold: 12 },
  { sign: "kangaroo", frames: 30 },
  ...pause,
  { sign: "eggbeater", frames: 30 },
  ...pause,
  { sign: "measure", frames: 30 },
  { hold: 12 },
]);
const sentence = await check({
  clip: three,
  mode: "sentence",
  targets: [SIGN_GLOSSES.kangaroo, SIGN_GLOSSES.eggbeater, SIGN_GLOSSES.measure],
});
assert(
  sentence.body.status === "graded" && sentence.body.passed,
  "three signs in order should pass the sentence",
  sentence,
);
const reversed = await check({
  clip: three,
  mode: "sentence",
  targets: [SIGN_GLOSSES.measure, SIGN_GLOSSES.kangaroo],
});
assert(
  reversed.body.status === "graded" && !reversed.body.passed,
  "signs in the wrong order should not pass",
  reversed,
);

const noHands = await check({ clip: one, targets: ["HELLO"], handFrames: 0 });
assert(
  noHands.body.status === "unclear" && noHands.body.reason === "no-hands",
  "missing hands should be unclear, not a miss",
  noHands,
);
const unknown = await check({ clip: one, targets: ["THANKYOU"] });
assert(unknown.http === 400, "signs outside the model should be rejected", unknown);

console.log(
  JSON.stringify(
    {
      single: `${right.body.grade.verdict} (${(right.body.grade.targetProb * 100).toFixed(0)}%)`,
      sentence: sentence.body.grades.map((g) => `${g.target} ${g.verdict}`),
      ok: true,
    },
    null,
    2,
  ),
);
