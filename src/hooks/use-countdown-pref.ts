"use client";

import { useCallback, useEffect, useState } from "react";

const KEY = "signspeak.countdown";
export const COUNTDOWN_SECONDS = 3;

/**
 * A short count-in before recording, so someone signing alone at an iPad or
 * laptop can tap Start and still get both hands in place. On by default.
 */
export function useCountdownPref() {
  const [countdown, setCountdown] = useState(true);

  useEffect(() => {
    let stored: string | null = null;
    try {
      stored = window.localStorage.getItem(KEY);
    } catch {
      stored = null;
    }
    // Browser preference is only available after mount.
    // eslint-disable-next-line react-hooks/set-state-in-effect -- localStorage is a mount-time read
    if (stored === "0") setCountdown(false);
  }, []);

  const toggleCountdown = useCallback(() => {
    setCountdown((current) => {
      const next = !current;
      try {
        window.localStorage.setItem(KEY, next ? "1" : "0");
      } catch {
        // Private mode: keep the choice for this visit only.
      }
      return next;
    });
  }, []);

  return { countdown, toggleCountdown };
}
