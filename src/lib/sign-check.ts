import { ASL_CITIZEN_GLOSSES, friendlyGloss } from "@/lib/asl-citizen";

/**
 * Lesson grading. The translator asks "what was signed?" and needs a confident
 * top-1. A lesson already knows the answer, so it asks "how likely is the sign
 * we asked for?" That is kinder to a webcam learner: the target only has to be
 * near the top of the model's 200 guesses, not beat every other sign by a mile.
 */

/** Top guess and at least this likely: a clean read. */
export const GREAT_MIN_PROB = 0.35;
/** In the top few with a real share of the vote, or likely on its own: a pass. */
export const PASS_MAX_RANK = 3;
export const PASS_RANKED_MIN_PROB = 0.05;
export const PASS_MIN_PROB = 0.12;

export type SignVerdict = "great" | "good" | "miss";

export type SignGuess = { gloss: string; label: string; confidence: number };

export type SignGrade = {
  target: string;
  verdict: SignVerdict;
  /** Probability the model gave the target sign. */
  targetProb: number;
  /** 1 = the model's top guess. */
  rank: number;
  /** What the model thought it saw most. */
  guess: SignGuess;
};

export type CheckSignResponse =
  | {
      status: "graded";
      mode: "sign";
      grade: SignGrade;
    }
  | {
      status: "graded";
      mode: "sentence";
      /** One grade per target sign, in signed order. */
      grades: SignGrade[];
      passed: boolean;
    }
  | {
      /** Not the learner's fault: no heart lost. */
      status: "unclear";
      reason: "no-hands" | "too-short" | "unavailable";
      message: string;
    };

const GLOSS_INDEX = new Map<string, number>(
  ASL_CITIZEN_GLOSSES.map((gloss, index) => [gloss, index]),
);

export function isKnownGloss(gloss: string) {
  return GLOSS_INDEX.has(gloss);
}

/** Grade one window of the clip against the sign we asked for. */
export function gradeProbabilities(probs: ArrayLike<number>, target: string): SignGrade {
  const id = GLOSS_INDEX.get(target);
  let bestId = 0;
  for (let i = 1; i < probs.length; i++) if (probs[i] > probs[bestId]) bestId = i;
  const bestGloss = ASL_CITIZEN_GLOSSES[bestId] ?? "";
  const guess = {
    gloss: bestGloss,
    label: friendlyGloss(bestGloss),
    confidence: probs[bestId] ?? 0,
  };
  if (id === undefined) {
    return { target, verdict: "miss", targetProb: 0, rank: probs.length, guess };
  }
  const targetProb = probs[id] ?? 0;
  let rank = 1;
  for (let i = 0; i < probs.length; i++) if (probs[i] > targetProb) rank += 1;
  return { target, verdict: verdictFor(targetProb, rank), targetProb, rank, guess };
}

export function verdictFor(targetProb: number, rank: number): SignVerdict {
  if (rank === 1 && targetProb >= GREAT_MIN_PROB) return "great";
  if (targetProb >= PASS_MIN_PROB) return "good";
  if (rank <= PASS_MAX_RANK && targetProb >= PASS_RANKED_MIN_PROB) return "good";
  return "miss";
}

const VERDICT_ORDER: Record<SignVerdict, number> = { miss: 0, good: 1, great: 2 };

/** Best of several grades for the same target (whole clip vs. its pieces). */
export function bestGrade(grades: SignGrade[]): SignGrade | null {
  let best: SignGrade | null = null;
  for (const grade of grades) {
    if (
      !best ||
      VERDICT_ORDER[grade.verdict] > VERDICT_ORDER[best.verdict] ||
      (grade.verdict === best.verdict && grade.targetProb > best.targetProb)
    ) {
      best = grade;
    }
  }
  return best;
}

/**
 * Sentence: walk the clip's pieces in order and find each target sign after
 * the previous one. A target that never passes is graded on its best piece so
 * the learner sees which sign to work on.
 */
export function gradeSentence(
  pieces: Array<ArrayLike<number>>,
  targets: string[],
): { grades: SignGrade[]; passed: boolean } {
  const grades: SignGrade[] = [];
  let cursor = 0;
  for (const target of targets) {
    let found: { grade: SignGrade; index: number } | null = null;
    for (let i = cursor; i < pieces.length; i++) {
      const grade = gradeProbabilities(pieces[i], target);
      // Take the first passing piece so the next sign can use the rest.
      if (grade.verdict !== "miss") {
        found = { grade, index: i };
        break;
      }
    }
    if (found) {
      grades.push(found.grade);
      cursor = found.index + 1;
      continue;
    }
    // Not found in order. Report the closest read anywhere, but it is a miss:
    // the sign was out of order or not there.
    const fallback = bestGrade(pieces.map((piece) => gradeProbabilities(piece, target)));
    grades.push(
      fallback ? { ...fallback, verdict: "miss" } : {
        target,
        verdict: "miss",
        targetProb: 0,
        rank: ASL_CITIZEN_GLOSSES.length,
        guess: { gloss: "", label: "", confidence: 0 },
      },
    );
  }
  return { grades, passed: grades.every((grade) => grade.verdict !== "miss") };
}
