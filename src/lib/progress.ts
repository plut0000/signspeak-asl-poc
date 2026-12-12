import { ALL_LESSONS } from "@/lib/course";

/** Saved on this device only. No account, no server. */
export type Progress = {
  v: 1;
  xp: number;
  /** lessonId → best stars (1–3). */
  completed: Record<string, number>;
  streak: { count: number; last: string };
};

export const PROGRESS_KEY = "signspeak.progress";

export const EMPTY_PROGRESS: Progress = {
  v: 1,
  xp: 0,
  completed: {},
  streak: { count: 0, last: "" },
};

/** Local calendar day, YYYY-MM-DD. */
export function dayKey(date: Date) {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function previousDay(day: string) {
  const [y, m, d] = day.split("-").map(Number);
  return dayKey(new Date(y, m - 1, d - 1));
}

export function parseProgress(raw: string | null): Progress {
  if (!raw) return EMPTY_PROGRESS;
  try {
    const value = JSON.parse(raw) as Partial<Progress>;
    if (value?.v !== 1) return EMPTY_PROGRESS;
    return {
      v: 1,
      xp: Math.max(0, Number(value.xp) || 0),
      completed:
        value.completed && typeof value.completed === "object" ? value.completed : {},
      streak: {
        count: Math.max(0, Number(value.streak?.count) || 0),
        last: typeof value.streak?.last === "string" ? value.streak.last : "",
      },
    };
  } catch {
    return EMPTY_PROGRESS;
  }
}

/** The streak still counts if you practiced today or yesterday. */
export function liveStreak(progress: Progress, today: string) {
  const { count, last } = progress.streak;
  if (!last) return 0;
  return last === today || last === previousDay(today) ? count : 0;
}

export function practicedToday(progress: Progress, today: string) {
  return progress.streak.last === today;
}

export function completeLesson(
  progress: Progress,
  input: { lessonId: string; xp: number; stars: number; today: string },
): Progress {
  const { lessonId, xp, stars, today } = input;
  const { count, last } = progress.streak;
  const streakCount =
    last === today ? count : last === previousDay(today) ? count + 1 : 1;
  return {
    v: 1,
    xp: progress.xp + Math.max(0, xp),
    completed: {
      ...progress.completed,
      [lessonId]: Math.max(progress.completed[lessonId] ?? 0, stars),
    },
    streak: { count: streakCount, last: today },
  };
}

/** First lesson not finished yet; null once the whole course is done. */
export function currentLessonId(progress: Progress) {
  return ALL_LESSONS.find((lesson) => !progress.completed[lesson.id])?.id ?? null;
}

/** A lesson opens once every lesson before it is finished. */
export function lessonUnlocked(progress: Progress, lessonId: string) {
  for (const lesson of ALL_LESSONS) {
    if (lesson.id === lessonId) return true;
    if (!progress.completed[lesson.id]) return false;
  }
  return false;
}

/** 3 stars: no misses or skips. 2: one. 1: finished. */
export function starsFor(misses: number, skips: number) {
  const slips = misses + skips;
  return slips === 0 ? 3 : slips === 1 ? 2 : 1;
}
