import {
  assessLandmarkQuality,
  isDedicatedEnabled,
  MAX_LANDMARK_FRAMES,
  POS_DIM,
} from "@/lib/asl-citizen";
import { predictProbabilities } from "@/lib/asl-infer";
import { decodeLandmarkBuffer, landmarksToFeatures } from "@/lib/asl-preprocess";
import { clientIp, takeCheckSlot } from "@/lib/rate-limit";
import {
  bestGrade,
  gradeProbabilities,
  gradeSentence,
  isKnownGloss,
  type CheckSignResponse,
} from "@/lib/sign-check";
import { estimateLandmarkFps, segmentSigns } from "@/lib/sign-segmentation";
import { NextResponse } from "next/server";

export const runtime = "nodejs";
export const maxDuration = 30;

const MAX_LANDMARK_BYTES = MAX_LANDMARK_FRAMES * POS_DIM * 4;
const MAX_TARGETS = 6;

function unclear(
  reason: "no-hands" | "too-short" | "unavailable",
  message: string,
): NextResponse<CheckSignResponse> {
  return NextResponse.json({ status: "unclear", reason, message });
}

/**
 * Lesson check: landmarks only (no video), graded against the sign or signs
 * the lesson asked for. Fast enough to feel live on a webcam.
 *
 * multipart fields: landmarks (Float32 frames × 225), frames, handFrames,
 * poseFrames, durationMs, targets (comma-separated glosses), mode
 * ("sign" | "sentence").
 */
export async function POST(request: Request) {
  if (!takeCheckSlot(clientIp(request))) {
    return NextResponse.json(
      { error: "Slow down a little — try again in a few seconds." },
      { status: 429 },
    );
  }
  if (!isDedicatedEnabled()) {
    return unclear("unavailable", "Sign checking is turned off on this server.");
  }
  const contentLength = Number(request.headers.get("content-length"));
  if (Number.isFinite(contentLength) && contentLength > MAX_LANDMARK_BYTES + 64_000) {
    return NextResponse.json({ error: "That take was too long." }, { status: 413 });
  }

  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return NextResponse.json({ error: "Nothing was sent." }, { status: 400 });
  }

  const mode = form.get("mode") === "sentence" ? "sentence" : "sign";
  const targets = String(form.get("targets") ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);
  if (
    targets.length === 0 ||
    targets.length > MAX_TARGETS ||
    !targets.every(isKnownGloss) ||
    (mode === "sign" && targets.length !== 1)
  ) {
    return NextResponse.json({ error: "Unknown sign." }, { status: 400 });
  }

  const landmarks = form.get("landmarks");
  const frames = Number(form.get("frames") ?? 0);
  const handFrames = Number(form.get("handFrames") ?? 0);
  const poseFrames = Number(form.get("poseFrames") ?? frames);
  const durationMs = Number(form.get("durationMs") ?? 0);
  if (frames === 0 || handFrames === 0) {
    return unclear(
      "no-hands",
      "We couldn't see your hands. Check your lighting and keep both hands in the frame.",
    );
  }
  if (
    !(landmarks instanceof File) ||
    landmarks.size > MAX_LANDMARK_BYTES ||
    !Number.isInteger(frames) ||
    frames <= 0 ||
    frames > MAX_LANDMARK_FRAMES
  ) {
    return unclear("too-short", "We didn't catch that. Try signing again.");
  }

  const quality = assessLandmarkQuality({ frames, poseFrames, handFrames });
  if (quality.reason) {
    return frames < 8
      ? unclear("too-short", "That was a bit quick. Sign again, nice and clear.")
      : unclear(
          "no-hands",
          "We couldn't see your hands. Step back a little and keep them in the frame.",
        );
  }

  let packed: Float32Array;
  try {
    packed = decodeLandmarkBuffer(await landmarks.arrayBuffer(), frames);
  } catch {
    return unclear("too-short", "We didn't catch that. Try signing again.");
  }

  try {
    const fps = estimateLandmarkFps(frames, durationMs > 0 ? durationMs : undefined);
    const { segments } = segmentSigns(packed, frames, { fps });
    const pieces: number[][] = [];
    for (const segment of segments.slice(0, 24)) {
      const length = segment.end - segment.start;
      if (length < 8 || segment.handFrames < 4) continue;
      pieces.push(
        await predictProbabilities(
          landmarksToFeatures(
            packed.subarray(segment.start * POS_DIM, segment.end * POS_DIM),
            length,
          ),
        ),
      );
    }

    if (mode === "sign") {
      // Whole take plus each piece: idle time before or after the sign
      // should not count against the learner.
      const whole = await predictProbabilities(landmarksToFeatures(packed, frames));
      const grade = bestGrade(
        [whole, ...pieces].map((probs) => gradeProbabilities(probs, targets[0])),
      )!;
      return NextResponse.json<CheckSignResponse>({ status: "graded", mode, grade });
    }

    if (pieces.length === 0) {
      pieces.push(await predictProbabilities(landmarksToFeatures(packed, frames)));
    }
    const { grades, passed } = gradeSentence(pieces, targets);
    return NextResponse.json<CheckSignResponse>({
      status: "graded",
      mode,
      grades,
      passed,
    });
  } catch (caught) {
    console.error("[signspeak] check-sign failed", caught);
    return unclear("unavailable", "Sign checking hiccuped. Try again, or skip this one.");
  }
}
