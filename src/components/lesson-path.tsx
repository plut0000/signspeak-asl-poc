"use client";

import { useProgress } from "@/hooks/use-progress";
import { COURSE, type Unit } from "@/lib/course";
import {
  currentLessonId,
  dayKey,
  lessonUnlocked,
  liveStreak,
  practicedToday,
} from "@/lib/progress";
import { cn } from "@/lib/utils";
import { Check, Flame, Lock, Star, Zap } from "lucide-react";
import Link from "next/link";

const UNIT_TONE: Record<Unit["color"], { chunk: string; text: string; soft: string }> = {
  signal: { chunk: "var(--signal)", text: "text-signal", soft: "bg-signal/12" },
  trace: { chunk: "var(--trace)", text: "text-trace", soft: "bg-trace/12" },
  berry: { chunk: "var(--berry)", text: "text-berry", soft: "bg-berry/12" },
};

/** Zigzag offsets for lesson bubbles, in rem: a winding path, not a list. */
const OFFSETS = [0, 3.5, 5, 3.5, 0, -3.5, -5, -3.5];

export function StatsBar({ className }: { className?: string }) {
  const { progress, hydrated } = useProgress();
  const today = dayKey(new Date());
  const streak = hydrated ? liveStreak(progress, today) : 0;
  const lit = hydrated && practicedToday(progress, today);
  return (
    <div className={cn("flex items-center gap-2", className)}>
      <span
        className={cn(
          "inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-sm font-extrabold tabular ring-1",
          lit ? "bg-signal/15 text-signal ring-signal/40" : "text-mist ring-rule",
        )}
        title={lit ? "You practiced today" : "Finish a lesson today to keep your streak"}
      >
        <Flame className="size-4" aria-hidden="true" />
        {streak}
        <span className="sr-only"> day streak</span>
      </span>
      <span className="inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-sm font-extrabold text-trace tabular ring-1 ring-rule">
        <Zap className="size-4" aria-hidden="true" />
        {hydrated ? progress.xp : 0}
        <span className="sr-only"> XP</span>
      </span>
    </div>
  );
}

export function LessonPath() {
  const { progress, hydrated } = useProgress();
  const current = hydrated ? currentLessonId(progress) : COURSE[0].lessons[0].id;
  const today = dayKey(new Date());
  const streak = hydrated ? liveStreak(progress, today) : 0;
  const doneToday = hydrated && practicedToday(progress, today);
  let bubbleIndex = 0;

  return (
    <div className="grid gap-10 lg:grid-cols-[minmax(0,1fr)_20rem] lg:gap-14">
      <div className="space-y-12">
        {COURSE.map((unit, unitIndex) => {
          const tone = UNIT_TONE[unit.color];
          const finished = unit.lessons.filter((l) => progress.completed[l.id]).length;
          return (
            <section key={unit.id} aria-labelledby={`unit-${unit.id}`} className="space-y-8">
              <header
                className="flex items-center justify-between gap-4 rounded-2xl px-5 py-4 text-backdrop"
                style={{ background: tone.chunk, boxShadow: `0 4px 0 color-mix(in oklab, ${tone.chunk} 60%, black)` }}
              >
                <div>
                  <p className="text-sm font-extrabold opacity-75">Unit {unitIndex + 1}</p>
                  <h2 id={`unit-${unit.id}`} className="text-2xl font-extrabold tracking-tight">
                    {unit.title}
                  </h2>
                  <p className="font-bold opacity-80">{unit.blurb}</p>
                </div>
                <p className="shrink-0 text-sm font-extrabold tabular opacity-75">
                  {hydrated ? finished : 0}/{unit.lessons.length}
                </p>
              </header>

              <ol className="flex flex-col items-center gap-7">
                {unit.lessons.map((lesson) => {
                  const offset = OFFSETS[bubbleIndex++ % OFFSETS.length];
                  const stars = hydrated ? (progress.completed[lesson.id] ?? 0) : 0;
                  const open = hydrated
                    ? lessonUnlocked(progress, lesson.id)
                    : lesson.id === current;
                  const isCurrent = lesson.id === current;
                  return (
                    <li
                      key={lesson.id}
                      className="flex flex-col items-center gap-2"
                      style={{ transform: `translateX(${offset}rem)` }}
                    >
                      {isCurrent ? (
                        <span className="pop-in relative rounded-xl bg-chalk px-3 py-1.5 text-sm font-extrabold text-backdrop after:absolute after:top-full after:left-1/2 after:-translate-x-1/2 after:border-8 after:border-transparent after:border-t-chalk">
                          {stars ? "Practice" : "Start"}
                        </span>
                      ) : null}
                      {open ? (
                        <Link
                          href={`/lesson/${lesson.id}`}
                          className={cn(
                            "btn-chunky size-20 rounded-full p-0",
                            isCurrent && "ring-4 ring-chalk/20 ring-offset-4 ring-offset-backdrop",
                          )}
                          style={{ ["--chunk" as string]: stars && !isCurrent ? "var(--success)" : tone.chunk }}
                          aria-label={`${lesson.title}: ${lesson.blurb}${stars ? `, ${stars} of 3 stars` : ""}`}
                        >
                          {stars ? (
                            <Check className="size-9" strokeWidth={3.5} aria-hidden="true" />
                          ) : (
                            <Star className="size-9 fill-current" aria-hidden="true" />
                          )}
                        </Link>
                      ) : (
                        <span
                          className="btn-chunky size-20 rounded-full p-0"
                          style={{ ["--chunk" as string]: "var(--panel-raised)", ["--chunk-ink" as string]: "var(--mist)" }}
                          aria-label={`${lesson.title}: locked`}
                        >
                          <Lock className="size-7" aria-hidden="true" />
                        </span>
                      )}
                      <div className="text-center">
                        <p className={cn("font-extrabold", open ? "text-chalk" : "text-mist")}>
                          {lesson.title}
                        </p>
                        <p className="gloss text-sm text-mist">{lesson.blurb}</p>
                        {stars ? (
                          <p className="mt-0.5 flex justify-center gap-0.5" aria-hidden="true">
                            {[1, 2, 3].map((n) => (
                              <Star
                                key={n}
                                className={cn(
                                  "size-3.5",
                                  n <= stars ? "fill-signal text-signal" : "text-rule",
                                )}
                              />
                            ))}
                          </p>
                        ) : null}
                      </div>
                    </li>
                  );
                })}
              </ol>
            </section>
          );
        })}
        {hydrated && current === null ? (
          <p className="pop-in rounded-2xl bg-success/12 px-5 py-4 text-center font-extrabold text-success ring-1 ring-success/40">
            You finished every lesson! Replay any of them to keep your streak going.
          </p>
        ) : null}
      </div>

      <aside className="space-y-5 lg:sticky lg:top-6 lg:self-start">
        <div className="space-y-3 rounded-2xl bg-panel p-5 ring-1 ring-rule">
          <div className="flex items-center gap-3">
            <span
              className={cn(
                "grid size-12 place-items-center rounded-2xl",
                doneToday ? "bg-signal/15 text-signal" : "bg-panel-raised text-mist",
              )}
            >
              <Flame className="size-7" aria-hidden="true" />
            </span>
            <div>
              <p className="text-xl font-extrabold tabular">
                {streak} day{streak === 1 ? "" : "s"}
              </p>
              <p className="text-sm text-mist">
                {doneToday
                  ? "Streak safe for today. Nice!"
                  : streak
                    ? "Do a lesson today to keep it going."
                    : "Finish a lesson to start a streak."}
              </p>
            </div>
          </div>
        </div>
        <div className="space-y-2 rounded-2xl bg-panel p-5 ring-1 ring-rule">
          <p className="font-extrabold">How it works</p>
          <ul className="space-y-1.5 text-sm leading-6 text-mist">
            <li>Learn a sign, then sign it to the camera. It checks you right away.</li>
            <li>Wrong answers cost a heart. You get 3 per lesson.</li>
            <li>Bad lighting? Skip a sign for free.</li>
            <li>Your progress stays on this device.</li>
          </ul>
        </div>
        <Link
          href="/translate"
          className="block rounded-2xl p-5 ring-1 ring-rule transition-colors hover:bg-panel"
        >
          <p className="font-extrabold">Free signing</p>
          <p className="text-sm leading-6 text-mist">
            Sign anything from the 200-sign list and see it in English.
          </p>
        </Link>
      </aside>
    </div>
  );
}
