import {
  DEDICATED_MODEL_DIRNAME,
  DEDICATED_ONNX_FILENAME,
  FEAT_DIM,
  TARGET_LEN,
  friendlyGloss,
  glossFromId,
} from "@/lib/asl-citizen";
import { InferenceSession, Tensor } from "onnxruntime-node";
import path from "node:path";

export type DedicatedPrediction = {
  gloss: string;
  glossLabel: string;
  confidence: number;
  margin: number;
  entropy: number;
  normalizedEntropy: number;
  top: Array<{ gloss: string; glossLabel: string; confidence: number }>;
};

const MODEL_PATH = path.join(
  process.cwd(),
  "models",
  DEDICATED_MODEL_DIRNAME,
  DEDICATED_ONNX_FILENAME,
);

let sessionPromise: Promise<InferenceSession> | null = null;

function getSession() {
  if (!sessionPromise) {
    sessionPromise = InferenceSession.create(MODEL_PATH, {
      executionProviders: ["cpu"],
    });
  }
  return sessionPromise;
}

/** Softmax over all classes, indexed by class id (see glossFromId). */
export async function predictProbabilities(features: Float32Array): Promise<number[]> {
  if (features.length !== TARGET_LEN * FEAT_DIM) {
    throw new Error(
      `Dedicated model expected ${TARGET_LEN * FEAT_DIM} features, got ${features.length}.`,
    );
  }

  const session = await getSession();
  const input = new Tensor("float32", features, [1, TARGET_LEN, FEAT_DIM]);
  const outputs = await session.run({ features: input });
  const first = Object.values(outputs)[0];
  return softmax(Array.from(first.data as Float32Array));
}

export async function predictGloss(features: Float32Array): Promise<DedicatedPrediction> {
  return predictionFromProbabilities(await predictProbabilities(features));
}

export function predictionFromProbabilities(probs: number[]): DedicatedPrediction {
  const ranked = probs
    .map((confidence, id) => {
      const gloss = glossFromId(id);
      return {
        gloss,
        glossLabel: friendlyGloss(gloss),
        confidence,
      };
    })
    .sort((a, b) => b.confidence - a.confidence);

  const top = ranked.slice(0, 3);
  const best = top[0] ?? {
    gloss: "",
    glossLabel: "",
    confidence: 0,
  };
  const second = top[1]?.confidence ?? 0;
  const entropy = softmaxEntropy(probs);

  return {
    gloss: best.gloss,
    glossLabel: best.glossLabel,
    confidence: best.confidence,
    margin: best.confidence - second,
    entropy,
    normalizedEntropy: entropy / Math.log(Math.max(probs.length, 2)),
    top,
  };
}

function softmax(logits: number[]) {
  const max = Math.max(...logits);
  const exps = logits.map((value) => Math.exp(value - max));
  const sum = exps.reduce((total, value) => total + value, 0);
  return exps.map((value) => value / sum);
}

function softmaxEntropy(probs: number[]) {
  let entropy = 0;
  for (const probability of probs) {
    if (probability > 0) entropy -= probability * Math.log(probability);
  }
  return entropy;
}
