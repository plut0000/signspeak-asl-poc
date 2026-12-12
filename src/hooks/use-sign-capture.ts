"use client";

import { useCamera } from "@/hooks/use-camera";
import { useLandmarkTracker } from "@/hooks/use-landmark-tracker";
import type { CheckSignResponse } from "@/lib/sign-check";
import { useCallback, useEffect, useRef, useState } from "react";

export type CapturePhase = "idle" | "countdown" | "capturing" | "checking";

export type CaptureResult =
  | CheckSignResponse
  | { status: "error"; message: string }
  | { status: "cancelled" };

const COUNT_FROM = 3;
const COUNT_STEP_MS = 750;
const POLL_MS = 100;
/** Hands must show up for this long before lowering them can end a take. */
const MIN_HANDS_MS = 450;

const LIMITS = {
  sign: { maxMs: 5_000, quietMs: 700 },
  // Signers pause between signs, so wait longer before calling it done.
  sentence: { maxMs: 12_000, quietMs: 1_600 },
} as const;

/**
 * Camera + hand tracking + one graded take for a lesson step.
 * check() counts in, records landmarks until the learner lowers their hands
 * (or a time limit), and asks the server how close the sign was.
 */
export function useSignCapture() {
  const camera = useCamera();
  const tracker = useLandmarkTracker();
  const [phase, setPhase] = useState<CapturePhase>("idle");
  const [count, setCount] = useState(0);
  /** 0–1 of the take's time limit, for the progress ring. */
  const [elapsed, setElapsed] = useState(0);
  const cancelRef = useRef<(() => void) | null>(null);
  const finishRef = useRef<(() => void) | null>(null);
  const abortRef = useRef<AbortController | null>(null);

  const { videoRef, status: cameraStatus } = camera;
  const { prepare, watch, start, stop, getLatestStatus } = tracker;

  useEffect(() => {
    if (cameraStatus !== "ready") return;
    let cancelled = false;
    void prepare().then((ok) => {
      if (!cancelled && ok) watch(videoRef.current);
    });
    return () => {
      cancelled = true;
    };
  }, [cameraStatus, prepare, videoRef, watch]);

  useEffect(
    () => () => {
      cancelRef.current?.();
      abortRef.current?.abort();
      stop({ disconnect: true });
    },
    [stop],
  );

  const check = useCallback(
    (input: { mode: "sign" | "sentence"; targets: string[] }) =>
      new Promise<CaptureResult>((resolve) => {
        const video = videoRef.current;
        if (!video || cameraStatus !== "ready") {
          resolve({ status: "error", message: "Turn on your camera first." });
          return;
        }
        const limits = LIMITS[input.mode];
        const timers: number[] = [];
        let done = false;
        const clear = () => timers.forEach((id) => window.clearInterval(id));

        const settle = (result: CaptureResult) => {
          if (done) return;
          done = true;
          clear();
          cancelRef.current = null;
          finishRef.current = null;
          setCount(0);
          setElapsed(0);
          setPhase("idle");
          resolve(result);
        };

        cancelRef.current = () => {
          stop();
          settle({ status: "cancelled" });
        };

        const submit = async () => {
          if (done) return;
          clear();
          finishRef.current = null;
          const capture = stop();
          const durationMs = performance.now() - startedAt;
          setPhase("checking");
          setElapsed(0);
          const form = new FormData();
          const bytes = new Uint8Array(capture.packed.byteLength);
          bytes.set(
            new Uint8Array(
              capture.packed.buffer,
              capture.packed.byteOffset,
              capture.packed.byteLength,
            ),
          );
          form.append(
            "landmarks",
            new Blob([bytes], { type: "application/octet-stream" }),
            "landmarks.bin",
          );
          form.append("frames", String(capture.frames));
          form.append("poseFrames", String(capture.poseFrames));
          form.append("handFrames", String(capture.handFrames));
          form.append("durationMs", String(Math.round(durationMs)));
          form.append("targets", input.targets.join(","));
          form.append("mode", input.mode);
          const controller = new AbortController();
          abortRef.current = controller;
          try {
            const response = await fetch("/api/check-sign", {
              method: "POST",
              body: form,
              signal: controller.signal,
            });
            const payload = (await response.json()) as CheckSignResponse | { error?: string };
            if (!response.ok || !("status" in payload)) {
              settle({
                status: "error",
                message:
                  ("error" in payload && payload.error) ||
                  "Couldn't check that one. Try again.",
              });
              return;
            }
            settle(payload);
          } catch (caught) {
            if (caught instanceof DOMException && caught.name === "AbortError") {
              settle({ status: "cancelled" });
              return;
            }
            settle({
              status: "error",
              message: "Couldn't reach SignSpeak. Check your connection and try again.",
            });
          }
        };

        let startedAt = 0;
        const beginCapture = () => {
          if (!start(video)) {
            settle({
              status: "error",
              message: "Hand tracking isn't ready yet. Give it a second.",
            });
            return;
          }
          setPhase("capturing");
          startedAt = performance.now();
          let handsMs = 0;
          let lastHandsAt = startedAt;
          let lastTick = startedAt;
          finishRef.current = () => void submit();
          timers.push(
            window.setInterval(() => {
              const now = performance.now();
              const dt = now - lastTick;
              lastTick = now;
              if (getLatestStatus().hands > 0) {
                handsMs += dt;
                lastHandsAt = now;
              }
              setElapsed(Math.min(1, (now - startedAt) / limits.maxMs));
              const quiet = now - lastHandsAt;
              if (
                (handsMs >= MIN_HANDS_MS && quiet >= limits.quietMs) ||
                now - startedAt >= limits.maxMs
              ) {
                void submit();
              }
            }, POLL_MS),
          );
        };

        setPhase("countdown");
        setCount(COUNT_FROM);
        let left = COUNT_FROM;
        timers.push(
          window.setInterval(() => {
            left -= 1;
            if (left > 0) {
              setCount(left);
              return;
            }
            clear();
            timers.length = 0;
            setCount(0);
            beginCapture();
          }, COUNT_STEP_MS),
        );
      }),
    [cameraStatus, getLatestStatus, start, stop, videoRef],
  );

  /** End the take now (the learner tapped Done). */
  const finish = useCallback(() => finishRef.current?.(), []);
  const cancel = useCallback(() => {
    abortRef.current?.abort();
    cancelRef.current?.();
  }, []);

  return {
    videoRef,
    cameraStatus,
    cameraError: camera.error,
    startCamera: camera.start,
    trackerStatus: tracker.status,
    getLatestFrame: tracker.getLatestFrame,
    getPerfStats: tracker.getPerfStats,
    getLatestStatus,
    phase,
    count,
    elapsed,
    check,
    finish,
    cancel,
  };
}
