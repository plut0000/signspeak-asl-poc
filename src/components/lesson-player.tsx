"use client";

import { Confetti } from "@/components/confetti";
import { LandmarkOverlay } from "@/components/landmark-overlay";
import { useProgress } from "@/hooks/use-progress";
import { useSignCapture, type CaptureResult } from "@/hooks/use-sign-capture";
import { useSpeech } from "@/hooks/use-speech";
import { useWakeLock } from "@/hooks/use-wake-lock";
import {
  findLesson,
  HEARTS_PER_LESSON,
  nextLessonId,
  SIGNS,
  xpForStep,
  type LessonStep,
} from "@/lib/course";
import { completeLesson, dayKey, liveStreak, starsFor } from "@/lib/progress";
import type { SignGrade } from "@/lib/sign-check";
import { cn } from "@/lib/utils";
import {
  Camera,
  Check,
  ExternalLink,
  Flame,
  Heart,
  LoaderCircle,
  Star,
  X,
  Zap,
} from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";

type Feedback = {
  tone: "great" | "good" | "miss" | "unclear" | "skip";
  title: string;
  body?: string;
  /** Per-sign results for a sentence. */
  grades?: SignGrade[];
  /** Show Try again (the step is not passed yet). */
  retry?: boolean;
};

type Screen = "lesson" | "out-of-hearts" | "done";

const PRAISE = ["Nailed it!", "Awesome!", "Perfect!", "You got it!"];
const GOOD = ["Nice!", "Good job!", "Looking good!"];

function pick(list: string[], seed: number) {
  return list[seed % list.length];
}

function word(gloss: string) {
  return SIGNS[gloss]?.word ?? gloss.toLowerCase();
}

/** Stable shuffle so options don't jump around on re-render. */
function shuffled<T>(items: T[], seed: number) {
  const out = [...items];
  let s = seed * 9301 + 49297;
  for (let i = out.length - 1; i > 0; i--) {
    s = (s * 9301 + 49297) % 233280;
    const j = Math.floor((s / 233280) * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

function needsCamera(step: LessonStep) {
  return step.kind === "warmup" || step.kind === "sign" || step.kind === "sentence";
}

export function LessonPlayer({ lessonId }: { lessonId: string }) {
  const found = findLesson(lessonId)!;
  const { lesson, unit } = found;
  const router = useRouter();
  const { save } = useProgress();
  const {
    videoRef,
    cameraStatus,
    cameraError,
    startCamera,
    trackerStatus,
    getLatestFrame,
    getPerfStats,
    getLatestStatus,
    phase,
    count,
    elapsed,
    check,
    finish: finishTake,
    cancel: cancelTake,
  } = useSignCapture();
  const { speak, unlock: unlockSpeech } = useSpeech();

  const [stepIndex, setStepIndex] = useState(0);
  const [hearts, setHearts] = useState(HEARTS_PER_LESSON);
  const [heartPulse, setHeartPulse] = useState(0);
  const [xp, setXp] = useState(0);
  const [misses, setMisses] = useState(0);
  const [skips, setSkips] = useState(0);
  const [feedback, setFeedback] = useState<Feedback | null>(null);
  const [screen, setScreen] = useState<Screen>("lesson");
  const [confetti, setConfetti] = useState(0);
  const [confirmQuit, setConfirmQuit] = useState(false);
  const [result, setResult] = useState<{ stars: number; streak: number } | null>(null);
  const [quizChoice, setQuizChoice] = useState<string | null>(null);
  const missedThisStep = useRef(false);

  useWakeLock(cameraStatus === "ready");

  const step = lesson.steps[stepIndex];
  const total = lesson.steps.length;
  const progressPct = ((stepIndex + (feedback && !feedback.retry ? 1 : 0)) / total) * 100;

  const loseHeart = useCallback(() => {
    setMisses((m) => m + 1);
    setHeartPulse((n) => n + 1);
    setHearts((h) => {
      const next = h - 1;
      if (next <= 0) window.setTimeout(() => setScreen("out-of-hearts"), 900);
      return Math.max(0, next);
    });
  }, []);

  const finishLesson = useCallback(() => {
    const today = dayKey(new Date());
    const stars = starsFor(misses, skips);
    const bonus = 10;
    let streak = 0;
    save((current) => {
      const next = completeLesson(current, {
        lessonId: lesson.id,
        xp: xp + bonus,
        stars,
        today,
      });
      streak = liveStreak(next, today);
      return next;
    });
    setXp((v) => v + bonus);
    setResult({ stars, streak });
    setScreen("done");
    setConfetti((n) => n + 1);
  }, [lesson.id, misses, save, skips, xp]);

  const advance = useCallback(() => {
    setFeedback(null);
    setQuizChoice(null);
    missedThisStep.current = false;
    if (stepIndex + 1 >= total) {
      finishLesson();
      return;
    }
    setStepIndex((i) => i + 1);
  }, [finishLesson, stepIndex, total]);

  const pass = useCallback(
    (fb: Omit<Feedback, "retry">) => {
      // A retry after a miss still passes, but for half the XP.
      const earned = xpForStep(step);
      setXp((v) => v + (missedThisStep.current ? Math.ceil(earned / 2) : earned));
      setFeedback(fb);
      if (fb.tone === "great") setConfetti((n) => n + 1);
    },
    [step],
  );

  const skip = useCallback(() => {
    cancelTake();
    // Skipping the camera warm-up is setup, not a slip.
    if (step.kind !== "warmup") setSkips((s) => s + 1);
    setFeedback({
      tone: "skip",
      title: "Skipped",
      body: "No worries. You can practice this one later.",
    });
  }, [cancelTake, step.kind]);

  const handleResult = useCallback(
    (res: CaptureResult) => {
      if (res.status === "cancelled") return;
      if (res.status === "error" || res.status === "unclear") {
        setFeedback({
          tone: "unclear",
          title: res.status === "unclear" && res.reason === "no-hands"
            ? "Couldn't see your hands"
            : "Hmm, let's try that again",
          body: `${res.message} No heart lost.`,
          retry: true,
        });
        return;
      }
      if (res.mode === "sign") {
        const { grade } = res;
        if (grade.verdict === "miss") {
          missedThisStep.current = true;
          loseHeart();
          setFeedback({
            tone: "miss",
            title: "Not quite",
            body: grade.guess.label
              ? `That looked more like “${grade.guess.label.toLowerCase()}”. Check the steps and try again.`
              : "Check the steps and try again.",
            retry: true,
          });
          return;
        }
        pass({
          tone: grade.verdict,
          title: grade.verdict === "great" ? pick(PRAISE, stepIndex) : pick(GOOD, stepIndex),
          body:
            grade.verdict === "great"
              ? `That's “${word(grade.target)}”.`
              : `That read as “${word(grade.target)}”. Keep it crisp for a perfect score.`,
        });
        return;
      }
      if (!res.passed) {
        missedThisStep.current = true;
        loseHeart();
        const missed = res.grades.filter((g) => g.verdict === "miss").map((g) => word(g.target));
        setFeedback({
          tone: "miss",
          title: "Almost there",
          body: `We didn't catch “${missed.join("”, “")}”. Pause a beat between signs and try again.`,
          grades: res.grades,
          retry: true,
        });
        return;
      }
      if (step.kind === "sentence") speak(step.english);
      const clean = res.grades.every((g) => g.verdict === "great");
      pass({
        tone: clean ? "great" : "good",
        title: clean ? "Perfect sentence!" : "You signed a sentence!",
        body: step.kind === "sentence" ? `“${step.english}”` : undefined,
        grades: res.grades,
      });
      setConfetti((n) => n + 1);
    },
    [loseHeart, pass, speak, step, stepIndex],
  );

  const runCheck = useCallback(async () => {
    unlockSpeech();
    if (step.kind === "sign") {
      handleResult(await check({ mode: "sign", targets: [step.sign] }));
    } else if (step.kind === "sentence") {
      handleResult(await check({ mode: "sentence", targets: step.signs }));
    }
  }, [check, handleResult, step, unlockSpeech]);

  const checkQuiz = useCallback(() => {
    if (step.kind !== "quiz" || !quizChoice) return;
    if (quizChoice === step.sign) {
      pass({ tone: "great", title: pick(PRAISE, stepIndex), body: `That's “${word(step.sign)}”.` });
      return;
    }
    missedThisStep.current = true;
    loseHeart();
    setFeedback({
      tone: "miss",
      title: "Not that one",
      body: `The answer is “${word(step.sign)}”.`,
    });
  }, [loseHeart, pass, quizChoice, step, stepIndex]);

  const retry = useCallback(() => {
    setFeedback(null);
    setQuizChoice(null);
  }, []);

  const restart = useCallback(() => {
    setStepIndex(0);
    setHearts(HEARTS_PER_LESSON);
    setXp(0);
    setMisses(0);
    setSkips(0);
    setFeedback(null);
    setQuizChoice(null);
    setScreen("lesson");
    missedThisStep.current = false;
  }, []);

  const cameraStep = needsCamera(step);

  // The big button at the bottom, as plain data so render never touches refs.
  type PrimaryKind =
    | "continue"
    | "retry"
    | "got-it"
    | "quiz"
    | "warmup"
    | "done"
    | "cancel"
    | "checking"
    | "check";
  const primaryKind: PrimaryKind = feedback
    ? feedback.retry
      ? "retry"
      : "continue"
    : step.kind === "learn"
      ? "got-it"
      : step.kind === "quiz"
        ? "quiz"
        : step.kind === "warmup"
          ? "warmup"
          : phase === "capturing"
            ? "done"
            : phase === "countdown"
              ? "cancel"
              : phase === "checking"
                ? "checking"
                : "check";
  const primaryLabel: Record<PrimaryKind, string> = {
    continue: "Continue",
    retry: "Try again",
    "got-it": "Got it",
    quiz: "Check",
    warmup: "Continue",
    done: "Done",
    cancel: "Cancel",
    checking: "Checking…",
    check: step.kind === "sentence" ? "Sign the sentence" : "Check my sign",
  };
  const primaryDisabled =
    primaryKind === "warmup" ||
    primaryKind === "checking" ||
    (primaryKind === "quiz" && !quizChoice) ||
    (primaryKind === "check" &&
      (cameraStatus !== "ready" || trackerStatus === "loading" || trackerStatus === "idle"));

  const onPrimary = () => {
    if (primaryDisabled) return;
    switch (primaryKind) {
      case "continue":
      case "got-it":
        advance();
        return;
      case "retry":
        retry();
        return;
      case "quiz":
        checkQuiz();
        return;
      case "done":
        finishTake();
        return;
      case "cancel":
        cancelTake();
        return;
      case "check":
        void runCheck();
        return;
    }
  };

  // End screens sit over the lesson so the camera stays mounted (and live)
  // for "Try again" or the next lesson.
  const next = nextLessonId(lesson.id);
  const overlay =
    screen === "done" && result ? (
      <div className="fixed inset-0 z-50 overflow-y-auto bg-backdrop">
        <LessonDone
          title={lesson.title}
          xp={xp}
          stars={result.stars}
          streak={result.streak}
          onContinue={() => router.push(next ? `/lesson/${next}` : "/")}
          nextLabel={next ? "Next lesson" : "Back to the path"}
        />
      </div>
    ) : screen === "out-of-hearts" ? (
      <div className="fixed inset-0 z-50 overflow-y-auto bg-backdrop">
        <div className="mx-auto flex min-h-full w-full max-w-md flex-col items-center justify-center gap-6 px-6 py-16 text-center">
          <Heart className="pop-in size-20 text-record" aria-hidden="true" />
          <div className="space-y-2">
            <h1 className="text-3xl font-extrabold">Out of hearts</h1>
            <p className="text-lg text-mist">
              Happens to everyone. Take a breath, check your lighting, and have
              another go.
            </p>
          </div>
          <div className="flex w-full flex-col gap-3">
            <button type="button" className="btn-chunky w-full" onClick={restart} autoFocus>
              Try the lesson again
            </button>
            <Link href="/" className="btn-chunky btn-chunky-ghost w-full">
              Back to the path
            </Link>
          </div>
        </div>
      </div>
    ) : null;

  return (
    <div className="flex min-h-full flex-col">
      {overlay ? null : <PrimaryKey action={onPrimary} />}
      {overlay}
      <Confetti fire={confetti} amount={screen === "done" ? 180 : 140} />

      {/* Top bar: quit, progress, hearts */}
      <div className="mx-auto flex w-full max-w-6xl items-center gap-4 px-4 pt-4 sm:px-6">
        <button
          type="button"
          onClick={() => setConfirmQuit(true)}
          className="grid size-11 shrink-0 place-items-center rounded-full text-mist hover:bg-panel hover:text-chalk"
          aria-label="Quit lesson"
        >
          <X className="size-6" aria-hidden="true" />
        </button>
        <div
          className="h-4 flex-1 overflow-hidden rounded-full bg-panel-raised"
          role="progressbar"
          aria-label="Lesson progress"
          aria-valuemin={0}
          aria-valuemax={total}
          aria-valuenow={stepIndex}
        >
          <div
            className="h-full rounded-full bg-success transition-[width] duration-500 ease-out motion-reduce:transition-none"
            style={{ width: `${Math.max(4, progressPct)}%` }}
          />
        </div>
        <span
          key={heartPulse}
          className={cn(
            "inline-flex items-center gap-1.5 text-lg font-extrabold tabular",
            heartPulse > 0 && "heart-lost",
            hearts > 0 ? "text-record" : "text-mist",
          )}
          aria-label={`${hearts} hearts left`}
        >
          <Heart className="size-6 fill-current" aria-hidden="true" />
          {hearts}
        </span>
      </div>

      {/* Step body */}
      <main
        className={cn(
          "mx-auto grid w-full max-w-6xl flex-1 gap-6 px-4 pt-6 pb-44 sm:px-6",
          cameraStep
            ? "lg:grid-cols-[minmax(0,0.85fr)_minmax(0,1.15fr)] lg:items-start lg:gap-10"
            : "md:grid-cols-[minmax(0,1fr)_minmax(0,0.8fr)] md:items-start md:gap-10",
        )}
      >
        <section aria-live="polite" className="min-w-0 space-y-5">
          <p className="text-sm font-extrabold tracking-wide text-mist uppercase">
            {unit.title} · {lesson.title}
          </p>
          <StepContent
            key={stepIndex}
            step={step}
            seed={stepIndex}
            quizChoice={quizChoice}
            onChoose={feedback ? undefined : setQuizChoice}
            trackerStatus={trackerStatus}
            getLatestStatus={getLatestStatus}
            onWarmupDone={() =>
              setFeedback({ tone: "great", title: "Looking good!", body: "Both hands are in view. Let's learn some signs." })
            }
            warmupLocked={Boolean(feedback)}
          />
          {cameraStep && !feedback ? (
            <button
              type="button"
              onClick={skip}
              className="min-h-11 rounded-full text-sm font-bold text-mist underline decoration-rule underline-offset-4 hover:text-chalk"
            >
              Can&apos;t sign right now? Skip this one
            </button>
          ) : null}
        </section>

        <LessonCamera
          videoRef={videoRef}
          cameraStatus={cameraStatus}
          cameraError={cameraError}
          startCamera={startCamera}
          trackerStatus={trackerStatus}
          getLatestFrame={getLatestFrame}
          getPerfStats={getPerfStats}
          phase={phase}
          count={count}
          elapsed={elapsed}
          compact={!cameraStep}
          hint={
            step.kind === "sentence"
              ? "Hold still for a beat between signs. Drop your hands when you finish."
              : step.kind === "sign"
                ? "Drop your hands when you're done, or tap Done."
                : step.kind === "learn"
                  ? "Try it in the mirror. Nothing is checked yet."
                  : undefined
          }
        />
      </main>

      {/* Feedback / action sheet */}
      <div
        className={cn(
          "fixed inset-x-0 bottom-0 z-40 border-t-2 pb-[env(safe-area-inset-bottom)]",
          !feedback && "border-rule bg-backdrop/95 backdrop-blur",
          feedback?.tone === "great" || feedback?.tone === "good"
            ? "sheet-up border-success/50 bg-[color-mix(in_oklab,var(--success)_14%,var(--backdrop))]"
            : null,
          feedback?.tone === "miss" &&
            "sheet-up border-record/50 bg-[color-mix(in_oklab,var(--record)_14%,var(--backdrop))]",
          (feedback?.tone === "unclear" || feedback?.tone === "skip") &&
            "sheet-up border-signal/40 bg-[color-mix(in_oklab,var(--signal)_10%,var(--backdrop))]",
        )}
      >
        <div className="mx-auto flex w-full max-w-6xl flex-col gap-4 px-4 py-5 sm:flex-row sm:items-center sm:justify-between sm:px-6">
          <div className="min-h-12 min-w-0" role="status" aria-live="assertive">
            {feedback ? (
              <div className="flex items-start gap-3">
                <span
                  className={cn(
                    "pop-in grid size-11 shrink-0 place-items-center rounded-full",
                    (feedback.tone === "great" || feedback.tone === "good") && "bg-success text-backdrop",
                    feedback.tone === "miss" && "bg-record text-backdrop",
                    (feedback.tone === "unclear" || feedback.tone === "skip") && "bg-signal text-backdrop",
                  )}
                  aria-hidden="true"
                >
                  {feedback.tone === "miss" ? (
                    <X className="size-6" strokeWidth={3} />
                  ) : feedback.tone === "unclear" ? (
                    <Camera className="size-5" />
                  ) : (
                    <Check className="size-6" strokeWidth={3} />
                  )}
                </span>
                <div className="min-w-0 space-y-1">
                  <p
                    className={cn(
                      "text-xl font-extrabold",
                      (feedback.tone === "great" || feedback.tone === "good") && "text-success",
                      feedback.tone === "miss" && "text-record",
                      (feedback.tone === "unclear" || feedback.tone === "skip") && "text-signal",
                    )}
                  >
                    {feedback.title}
                  </p>
                  {feedback.body ? <p className="text-chalk">{feedback.body}</p> : null}
                  {feedback.grades ? <GradeChips grades={feedback.grades} /> : null}
                </div>
              </div>
            ) : (
              <p className="hidden text-sm text-mist sm:block [@media(hover:hover)_and_(pointer:fine)]:sm:block">
                {step.kind === "quiz"
                  ? "Pick an answer."
                  : (step.kind === "sign" || step.kind === "sentence") && phase === "idle"
                    ? "Tip: press Return to start."
                    : null}
              </p>
            )}
          </div>
          <div className="flex shrink-0 gap-3">
            {feedback?.retry ? (
              <button type="button" className="btn-chunky btn-chunky-ghost flex-1 sm:flex-none" onClick={() => { setFeedback(null); skip(); }}>
                Skip
              </button>
            ) : null}
            <button
              type="button"
              className={cn(
                "btn-chunky min-w-44 flex-1 sm:flex-none",
                (feedback?.tone === "great" || feedback?.tone === "good") && "btn-chunky-success",
                feedback?.tone === "miss" && "btn-chunky-record",
                primaryKind === "done" && "btn-chunky-record",
              )}
              onClick={onPrimary}
              disabled={primaryDisabled}
            >
              {phase === "checking" && !feedback ? (
                <LoaderCircle className="size-5 animate-spin" aria-hidden="true" />
              ) : null}
              {primaryLabel[primaryKind]}
            </button>
          </div>
        </div>
      </div>

      {confirmQuit ? (
        <div
          className="fixed inset-0 z-50 grid place-items-center bg-backdrop/80 p-6 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
          aria-labelledby="quit-title"
        >
          <div className="pop-in w-full max-w-sm space-y-5 rounded-3xl bg-panel p-6 text-center ring-1 ring-rule">
            <h2 id="quit-title" className="text-2xl font-extrabold">
              Leave this lesson?
            </h2>
            <p className="text-mist">You&apos;ll lose your progress in this lesson.</p>
            <div className="flex flex-col gap-3">
              <button
                type="button"
                className="btn-chunky w-full"
                onClick={() => setConfirmQuit(false)}
                autoFocus
              >
                Keep learning
              </button>
              <button
                type="button"
                className="btn-chunky btn-chunky-ghost w-full"
                onClick={() => {
                  cancelTake();
                  router.push("/");
                }}
              >
                Quit
              </button>
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
}

/** Return or Space runs the main action (Mac keyboards). */
function PrimaryKey({ action }: { action: () => void }) {
  const actionRef = useRef(action);
  useEffect(() => {
    actionRef.current = action;
  }, [action]);
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Enter" && event.key !== " ") return;
      if (event.repeat || event.metaKey || event.ctrlKey || event.altKey) return;
      const target = event.target as HTMLElement | null;
      if (target?.closest("button, a, input, textarea, summary, [role=radio]")) return;
      event.preventDefault();
      actionRef.current();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);
  return null;
}

function GradeChips({ grades }: { grades: SignGrade[] }) {
  return (
    <ol className="flex flex-wrap gap-1.5 pt-1" aria-label="Each sign">
      {grades.map((grade, index) => (
        <li
          key={`${grade.target}-${index}`}
          className={cn(
            "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-sm font-bold ring-1",
            grade.verdict === "miss"
              ? "text-record ring-record/50"
              : "text-success ring-success/50",
          )}
        >
          {grade.verdict === "miss" ? (
            <X className="size-3.5" aria-hidden="true" />
          ) : (
            <Check className="size-3.5" aria-hidden="true" />
          )}
          <span className="gloss">{word(grade.target)}</span>
        </li>
      ))}
    </ol>
  );
}

function StepContent({
  step,
  seed,
  quizChoice,
  onChoose,
  trackerStatus,
  getLatestStatus,
  onWarmupDone,
  warmupLocked,
}: {
  step: LessonStep;
  seed: number;
  quizChoice: string | null;
  onChoose?: (gloss: string) => void;
  trackerStatus: TrackerStatus;
  getLatestStatus: () => { hands: number; body: boolean };
  onWarmupDone: () => void;
  warmupLocked: boolean;
}) {
  if (step.kind === "warmup") {
    return (
      <Warmup
        trackerStatus={trackerStatus}
        getLatestStatus={getLatestStatus}
        onDone={onWarmupDone}
        locked={warmupLocked}
      />
    );
  }

  if (step.kind === "learn") {
    const info = SIGNS[step.sign];
    return (
      <div className="space-y-5">
        <span className="pop-in inline-block rounded-full bg-signal px-3 py-1 text-sm font-extrabold text-backdrop">
          New sign
        </span>
        <h1 className="gloss text-6xl leading-none text-chalk sm:text-7xl">{info.word}</h1>
        <div className="space-y-3 rounded-2xl bg-panel p-5 ring-1 ring-rule">
          <p className="text-sm font-extrabold text-mist uppercase">How to sign it</p>
          <p className="text-xl leading-relaxed text-chalk">{info.how}</p>
          <p className="text-mist">💡 {info.tip}</p>
        </div>
        <a
          href={info.video}
          target="_blank"
          rel="noreferrer"
          className="inline-flex min-h-11 items-center gap-2 font-bold text-trace underline decoration-trace/40 underline-offset-4"
        >
          Watch a video of “{info.word}”
          <ExternalLink className="size-4" aria-hidden="true" />
        </a>
      </div>
    );
  }

  if (step.kind === "sign") {
    const info = SIGNS[step.sign];
    return (
      <div className="space-y-5">
        <p className="text-xl font-bold text-mist">
          {step.review ? "Quick review. Sign this:" : "Your turn. Sign this:"}
        </p>
        <h1 className="gloss text-6xl leading-none text-chalk sm:text-7xl">{info.word}</h1>
        <details className="group rounded-2xl bg-panel p-5 ring-1 ring-rule">
          <summary className="cursor-pointer list-none font-bold text-mist group-open:mb-2 [&::-webkit-details-marker]:hidden">
            Need a reminder?
          </summary>
          <p className="text-lg leading-relaxed text-chalk">{info.how}</p>
        </details>
      </div>
    );
  }

  if (step.kind === "sentence") {
    return (
      <div className="space-y-5">
        <p className="text-xl font-bold text-mist">Sign the whole sentence:</p>
        <h1 className="text-4xl leading-tight font-extrabold text-chalk sm:text-5xl">
          {step.english}
        </h1>
        <ol className="flex flex-wrap items-center gap-2" aria-label="Signs, in order">
          {step.signs.map((gloss, index) => (
            <li key={gloss} className="flex items-center gap-2">
              <span className="gloss rounded-xl bg-panel px-3 py-1.5 text-2xl text-chalk ring-1 ring-rule">
                {word(gloss)}
              </span>
              {index < step.signs.length - 1 ? (
                <span className="text-mist" aria-hidden="true">→</span>
              ) : null}
            </li>
          ))}
        </ol>
        <p className="text-mist">
          ASL word order isn&apos;t always English order. Sign them left to right.
        </p>
      </div>
    );
  }

  // quiz
  const info = SIGNS[step.sign];
  const options = shuffled([step.sign, ...step.others], seed + step.sign.length);
  return (
    <div className="space-y-5">
      <p className="text-xl font-bold text-mist">Which sign is this?</p>
      <blockquote className="rounded-2xl bg-panel p-5 text-xl leading-relaxed text-chalk ring-1 ring-rule">
        {info.how}
      </blockquote>
      <div role="radiogroup" aria-label="Answers" className="grid gap-3 sm:grid-cols-3 md:grid-cols-1 lg:grid-cols-3">
        {options.map((gloss) => {
          const selected = quizChoice === gloss;
          return (
            <button
              key={gloss}
              type="button"
              role="radio"
              aria-checked={selected}
              disabled={!onChoose}
              onClick={() => onChoose?.(gloss)}
              className={cn(
                "btn-chunky btn-chunky-ghost w-full text-xl",
                selected && "border-trace text-trace",
              )}
              style={selected ? { ["--lip" as string]: "var(--trace)" } : undefined}
            >
              {SIGNS[gloss].meaning}
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** First step of the course: make sure the camera can see both hands. */
function Warmup({
  trackerStatus: status,
  getLatestStatus,
  onDone,
  locked,
}: {
  trackerStatus: TrackerStatus;
  getLatestStatus: () => { hands: number; body: boolean };
  onDone: () => void;
  locked: boolean;
}) {
  const [hands, setHands] = useState(0);
  const [body, setBody] = useState(false);
  const [held, setHeld] = useState(0);
  const doneRef = useRef(false);
  const onDoneRef = useRef(onDone);

  useEffect(() => {
    onDoneRef.current = onDone;
  }, [onDone]);

  useEffect(() => {
    if (locked) return;
    let both = 0;
    let last = performance.now();
    const id = window.setInterval(() => {
      const now = performance.now();
      const s = getLatestStatus();
      setHands(s.hands);
      setBody(s.body);
      both = s.hands >= 2 ? both + (now - last) : Math.max(0, both - (now - last) / 2);
      last = now;
      setHeld(Math.min(1, both / 1200));
      if (both >= 1200 && !doneRef.current) {
        doneRef.current = true;
        onDoneRef.current();
      }
    }, 100);
    return () => window.clearInterval(id);
  }, [getLatestStatus, locked]);

  const items = [
    { ok: status === "ready" || status === "sampling", label: "Hand tracking is on" },
    { ok: body, label: "We can see you" },
    { ok: hands >= 1, label: "One hand up" },
    { ok: hands >= 2, label: "Both hands up" },
  ];

  return (
    <div className="space-y-5">
      <span className="inline-block rounded-full bg-trace px-3 py-1 text-sm font-extrabold text-backdrop">
        Warm-up
      </span>
      <h1 className="text-4xl leading-tight font-extrabold sm:text-5xl">
        Wave both hands at the camera
      </h1>
      <p className="text-lg text-mist">
        Sit back so your head, chest and hands all fit. Good light on your
        face and hands helps a lot.
      </p>
      <ul className="space-y-2.5">
        {items.map((item) => (
          <li key={item.label} className="flex items-center gap-3 text-lg">
            <span
              className={cn(
                "grid size-7 place-items-center rounded-full transition-colors",
                item.ok ? "bg-success text-backdrop" : "bg-panel-raised text-mist",
              )}
              aria-hidden="true"
            >
              {item.ok ? <Check className="size-4" strokeWidth={3} /> : null}
            </span>
            <span className={item.ok ? "text-chalk" : "text-mist"}>
              {item.label}
              <span className="sr-only">{item.ok ? " (done)" : ""}</span>
            </span>
          </li>
        ))}
      </ul>
      <div className="h-2.5 overflow-hidden rounded-full bg-panel-raised" aria-hidden="true">
        <div className="h-full rounded-full bg-success transition-[width] duration-150" style={{ width: `${held * 100}%` }} />
      </div>
    </div>
  );
}

type Capture = ReturnType<typeof useSignCapture>;
type TrackerStatus = Capture["trackerStatus"];

function LessonCamera({
  videoRef,
  cameraStatus,
  cameraError,
  startCamera,
  trackerStatus,
  getLatestFrame,
  getPerfStats,
  phase,
  count,
  elapsed,
  compact,
  hint,
}: Pick<
  Capture,
  | "videoRef"
  | "cameraStatus"
  | "cameraError"
  | "startCamera"
  | "trackerStatus"
  | "getLatestFrame"
  | "getPerfStats"
  | "phase"
  | "count"
  | "elapsed"
> & {
  compact: boolean;
  hint?: string;
}) {
  const ready = cameraStatus === "ready";
  return (
    <section aria-label="Camera" className={cn("min-w-0 space-y-3", compact && "md:pt-10")}>
      <div
        className={cn(
          "relative overflow-hidden rounded-3xl bg-black ring-2 ring-rule transition-shadow motion-reduce:transition-none",
          phase === "capturing" && "ring-4 ring-record",
          phase === "countdown" && "ring-4 ring-signal",
          compact && "mx-auto max-w-md",
        )}
      >
        <video
          ref={videoRef}
          className="aspect-4/3 h-auto w-full -scale-x-100 object-cover"
          playsInline
          muted
          autoPlay
          aria-label="Your camera, mirrored"
        />
        <LandmarkOverlay
          videoRef={videoRef}
          getLiveFrame={getLatestFrame}
          getPerfStats={getPerfStats}
          mirrored
          active={ready}
          draw
        />
        {!ready ? (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-4 bg-backdrop/90 p-6 text-center">
            {cameraStatus === "requesting" ? (
              <>
                <LoaderCircle className="size-7 animate-spin text-signal" aria-hidden="true" />
                <p className="text-mist">Waiting for the camera…</p>
              </>
            ) : (
              <>
                <Camera className="size-9 text-mist" aria-hidden="true" />
                <p className="max-w-xs text-mist">
                  {cameraError || "Lessons check your signs with the camera."}
                </p>
                <button type="button" className="btn-chunky" onClick={() => void startCamera()}>
                  Turn on camera
                </button>
              </>
            )}
          </div>
        ) : null}
        {ready && (trackerStatus === "loading" || trackerStatus === "idle") ? (
          <p className="absolute inset-x-0 bottom-3 mx-auto flex w-fit items-center gap-2 rounded-full bg-backdrop/90 px-4 py-2 text-sm font-bold text-chalk">
            <LoaderCircle className="size-4 animate-spin" aria-hidden="true" />
            Getting hand tracking ready…
          </p>
        ) : null}
        {phase === "countdown" ? (
          <div className="pointer-events-none absolute inset-0 grid place-items-center bg-backdrop/30">
            <span
              key={count}
              className="countdown-number text-[8rem] leading-none font-extrabold text-chalk drop-shadow-[0_4px_24px_rgba(0,0,0,0.6)]"
            >
              {count}
            </span>
          </div>
        ) : null}
        {phase === "capturing" ? (
          <>
            <p className="absolute top-3 left-1/2 flex -translate-x-1/2 items-center gap-2 rounded-full bg-backdrop/90 px-4 py-1.5 text-sm font-extrabold text-chalk">
              <span className="record-dot size-2.5 rounded-full bg-record" aria-hidden="true" />
              Go! Sign now
            </p>
            <div className="absolute inset-x-0 bottom-0 h-1.5 bg-backdrop/60" aria-hidden="true">
              <div className="h-full bg-record" style={{ width: `${elapsed * 100}%` }} />
            </div>
          </>
        ) : null}
        {phase === "checking" ? (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-3 bg-backdrop/75">
            <LoaderCircle className="size-9 animate-spin text-signal" aria-hidden="true" />
            <p className="text-lg font-extrabold">Checking your sign…</p>
          </div>
        ) : null}
      </div>
      {hint ? <p className="px-1 text-sm text-mist">{hint}</p> : null}
    </section>
  );
}

function LessonDone({
  title,
  xp,
  stars,
  streak,
  onContinue,
  nextLabel,
}: {
  title: string;
  xp: number;
  stars: number;
  streak: number;
  onContinue: () => void;
  nextLabel: string;
}) {
  const line = useMemo(
    () => (stars === 3 ? "Flawless!" : stars === 2 ? "Great work!" : "Lesson complete!"),
    [stars],
  );
  return (
    <div className="mx-auto flex min-h-full w-full max-w-lg flex-col items-center justify-center gap-8 px-6 py-16 pt-[max(4rem,env(safe-area-inset-top))] text-center">
      <div className="space-y-3">
        <p className="flex justify-center gap-2" aria-label={`${stars} of 3 stars`}>
          {[1, 2, 3].map((n) => (
            <Star
              key={n}
              className={cn(
                "pop-in size-14",
                n <= stars ? "fill-signal text-signal" : "text-rule",
              )}
              style={{ animationDelay: `${n * 140}ms` }}
              aria-hidden="true"
            />
          ))}
        </p>
        <h1 className="text-4xl font-extrabold">{line}</h1>
        <p className="text-lg text-mist">You finished “{title}”.</p>
      </div>
      <div className="grid w-full grid-cols-2 gap-4">
        <div className="pop-in rounded-2xl bg-trace/12 p-4 ring-2 ring-trace/50">
          <p className="text-sm font-extrabold text-trace uppercase">XP earned</p>
          <p className="flex items-center justify-center gap-1.5 text-3xl font-extrabold tabular">
            <Zap className="size-6 text-trace" aria-hidden="true" />
            {xp}
          </p>
        </div>
        <div className="pop-in rounded-2xl bg-signal/12 p-4 ring-2 ring-signal/50" style={{ animationDelay: "120ms" }}>
          <p className="text-sm font-extrabold text-signal uppercase">Streak</p>
          <p className="flex items-center justify-center gap-1.5 text-3xl font-extrabold tabular">
            <Flame className="size-6 text-signal" aria-hidden="true" />
            {streak} day{streak === 1 ? "" : "s"}
          </p>
        </div>
      </div>
      <div className="flex w-full flex-col gap-3">
        <button type="button" className="btn-chunky btn-chunky-success w-full" onClick={onContinue} autoFocus>
          {nextLabel}
        </button>
        <Link href="/" className="btn-chunky btn-chunky-ghost w-full">
          Back to the path
        </Link>
      </div>
    </div>
  );
}
