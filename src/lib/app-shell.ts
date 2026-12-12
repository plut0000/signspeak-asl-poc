/** True inside the SignSpeak iPad / Mac app (the Capacitor shell). */
export function inNativeApp() {
  if (typeof window === "undefined") return false;
  const cap = (window as Window & {
    Capacitor?: { isNativePlatform?: () => boolean };
  }).Capacitor;
  return Boolean(cap?.isNativePlatform?.());
}

/** The app's bundled launcher, opened to pick a different server. */
export const APP_LAUNCHER_URL = "capacitor://localhost/?change=1";
