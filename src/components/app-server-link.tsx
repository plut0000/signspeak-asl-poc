"use client";

import { APP_LAUNCHER_URL, inNativeApp } from "@/lib/app-shell";
import { useEffect, useState } from "react";

/** Inside the iPad / Mac app only: go back to the launcher to pick a server. */
export function AppServerLink() {
  const [native, setNative] = useState(false);

  useEffect(() => {
    // The Capacitor bridge is injected before hydration; read it after mount.
    // eslint-disable-next-line react-hooks/set-state-in-effect -- mount-time environment read
    setNative(inNativeApp());
  }, []);

  if (!native) return null;
  return (
    <a
      href={APP_LAUNCHER_URL}
      className="text-mist underline decoration-rule underline-offset-4 hover:text-chalk"
    >
      Change server
    </a>
  );
}
