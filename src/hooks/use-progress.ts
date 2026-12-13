"use client";

import {
  EMPTY_PROGRESS,
  parseProgress,
  PROGRESS_KEY,
  type Progress,
} from "@/lib/progress";
import { useCallback, useSyncExternalStore } from "react";

const listeners = new Set<() => void>();
let cachedRaw: string | null | undefined;
let cachedValue: Progress = EMPTY_PROGRESS;

function read(): Progress {
  let raw: string | null = null;
  try {
    raw = window.localStorage.getItem(PROGRESS_KEY);
  } catch {
    return cachedValue;
  }
  if (raw !== cachedRaw) {
    cachedRaw = raw;
    cachedValue = parseProgress(raw);
  }
  return cachedValue;
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  const onStorage = (event: StorageEvent) => {
    if (event.key === PROGRESS_KEY) listener();
  };
  window.addEventListener("storage", onStorage);
  return () => {
    listeners.delete(listener);
    window.removeEventListener("storage", onStorage);
  };
}

/** Learner progress from localStorage, shared by every component. */
export function useProgress() {
  const progress = useSyncExternalStore(subscribe, read, () => EMPTY_PROGRESS);
  const hydrated = useSyncExternalStore(
    subscribe,
    () => true,
    () => false,
  );

  const save = useCallback((update: (current: Progress) => Progress) => {
    const next = update(read());
    try {
      window.localStorage.setItem(PROGRESS_KEY, JSON.stringify(next));
    } catch {
      // Private mode: progress lasts until the tab closes.
      cachedRaw = JSON.stringify(next);
      cachedValue = next;
    }
    listeners.forEach((listener) => listener());
  }, []);

  return { progress, hydrated, save };
}
