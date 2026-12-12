#!/usr/bin/env node
// Course content, lesson grading and streak math. No app or model needed.
import { ASL_CITIZEN_GLOSSES } from "../src/lib/asl-citizen.ts";
import { COURSE, SIGNS, ALL_LESSONS, nextLessonId } from "../src/lib/course.ts";
import {
  completeLesson,
  currentLessonId,
  EMPTY_PROGRESS,
  lessonUnlocked,
  liveStreak,
  starsFor,
} from "../src/lib/progress.ts";
import {
  gradeProbabilities,
  gradeSentence,
  verdictFor,
} from "../src/lib/sign-check.ts";

function assert(condition: unknown, message: string) {
  if (!condition) {
    console.error("FAIL:", message);
    process.exit(1);
  }
}

const known = new Set<string>(ASL_CITIZEN_GLOSSES);

// Every sign the course teaches or checks is one the model can read.
for (const [gloss, info] of Object.entries(SIGNS)) {
  assert(known.has(gloss), `${gloss} is not one of the model's 200 signs`);
  assert(info.gloss === gloss, `${gloss} entry has the wrong gloss`);
}
const ids = new Set<string>();
for (const unit of COURSE) {
  for (const lesson of unit.lessons) {
    assert(!ids.has(lesson.id), `duplicate lesson id ${lesson.id}`);
    ids.add(lesson.id);
    const taught = new Set<string>();
    for (const step of lesson.steps) {
      const used =
        step.kind === "sentence"
          ? step.signs
          : step.kind === "quiz"
            ? [step.sign, ...step.others]
            : step.kind === "warmup"
              ? []
              : [step.sign];
      for (const gloss of used) assert(SIGNS[gloss], `${lesson.id} uses ${gloss} with no lesson card`);
      if (step.kind === "learn") taught.add(step.sign);
      if (step.kind === "quiz") {
        assert(new Set([step.sign, ...step.others]).size === step.others.length + 1, `${lesson.id} quiz repeats an answer`);
      }
    }
    assert(lesson.steps.at(-1)?.kind === "sentence", `${lesson.id} should end with a sentence`);
  }
}
const first = ALL_LESSONS[0];
assert(first.steps[0].kind === "warmup", "the first lesson starts with the camera warm-up");
assert(first.minutes <= 3, "the first lesson should take about 3 minutes");
assert(nextLessonId(first.id) === ALL_LESSONS[1].id, "next lesson follows course order");

// Grading.
const probs = new Array(ASL_CITIZEN_GLOSSES.length).fill(0.001);
const hello = ASL_CITIZEN_GLOSSES.indexOf("HELLO");
const name = ASL_CITIZEN_GLOSSES.indexOf("NAME");
const what = ASL_CITIZEN_GLOSSES.indexOf("WHAT1");
const one = [...probs];
one[hello] = 0.6;
one[name] = 0.2;
assert(gradeProbabilities(one, "HELLO").verdict === "great", "clear top-1 is great");
assert(gradeProbabilities(one, "NAME").verdict === "good", "runner-up passes as good");
assert(gradeProbabilities(one, "WHAT1").verdict === "miss", "unlikely target misses");
assert(gradeProbabilities(one, "WHAT1").guess.gloss === "HELLO", "miss reports the top guess");
assert(verdictFor(0.2, 1) === "good", "top-1 but soft is good, not great");

const piece = (id: number) => {
  const p = [...probs];
  p[id] = 0.7;
  return p;
};
assert(
  gradeSentence([piece(hello), piece(name), piece(what)], ["HELLO", "NAME", "WHAT1"]).passed,
  "in-order pieces pass",
);
assert(
  !gradeSentence([piece(what), piece(name), piece(hello)], ["HELLO", "NAME", "WHAT1"]).passed,
  "out-of-order pieces fail",
);
assert(
  gradeSentence([piece(hello), piece(hello), piece(name)], ["HELLO", "NAME"]).passed,
  "a sign split in two still passes",
);
const partial = gradeSentence([piece(hello), piece(what)], ["HELLO", "NAME", "WHAT1"]);
assert(
  !partial.passed && partial.grades.map((g) => g.verdict).join() === "great,miss,great",
  "a missing middle sign is the only miss",
);

// Progress.
let progress = EMPTY_PROGRESS;
assert(currentLessonId(progress) === first.id, "start at the first lesson");
assert(!lessonUnlocked(progress, ALL_LESSONS[1].id), "second lesson starts locked");
progress = completeLesson(progress, { lessonId: first.id, xp: 50, stars: 2, today: "2026-12-10" });
progress = completeLesson(progress, { lessonId: first.id, xp: 40, stars: 3, today: "2026-12-11" });
assert(progress.streak.count === 2, "practice on consecutive days grows the streak");
assert(progress.completed[first.id] === 3, "keep the best stars");
assert(progress.xp === 90, "XP adds up");
assert(lessonUnlocked(progress, ALL_LESSONS[1].id), "finishing a lesson unlocks the next");
assert(liveStreak(progress, "2026-12-12") === 2, "streak holds through the next day");
assert(liveStreak(progress, "2026-12-13") === 0, "missing a day breaks the streak");
progress = completeLesson(progress, { lessonId: first.id, xp: 10, stars: 1, today: "2026-12-14" });
assert(progress.streak.count === 1, "a broken streak restarts at 1");
assert(starsFor(0, 0) === 3 && starsFor(0, 1) === 2 && starsFor(2, 1) === 1, "stars");

console.log(
  JSON.stringify(
    {
      lessons: ALL_LESSONS.length,
      signs: Object.keys(SIGNS).length,
      firstLesson: first.steps.map((s) => s.kind).join(" → "),
      ok: true,
    },
    null,
    2,
  ),
);
