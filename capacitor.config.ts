import type { CapacitorConfig } from "@capacitor/cli";

/**
 * SignSpeak for iPad and Mac.
 *
 * The app is a native shell around the SignSpeak web app. Recognition stays
 * on the server (ONNX BiLSTM + Gemini key), so the shell needs a running
 * SignSpeak server: a Vercel deployment, or `npm run dev` on the same Mac.
 *
 * - SIGNSPEAK_SERVER_URL set at `npx cap sync ios` time: the app opens that
 *   server directly (good for a demo build).
 * - Not set: the app opens a small bundled launcher (app-shell/) that asks
 *   for the server address once and remembers it.
 */
const serverUrl = process.env.SIGNSPEAK_SERVER_URL?.trim().replace(/\/+$/, "");

const config: CapacitorConfig = {
  appId: "app.signspeak.asl",
  appName: "SignSpeak",
  webDir: "app-shell",
  backgroundColor: "#1d1b34",
  server: {
    ...(serverUrl ? { url: `${serverUrl}/demo` } : {}),
    // The launcher can open whichever server the user types in. Over https
    // Capacitor then grants the camera without a second web prompt; the iOS
    // camera permission (Info.plist) still asks once.
    allowNavigation: ["*"],
    // Shown when the server cannot be reached.
    errorPath: "offline.html",
  },
  ios: {
    contentInset: "never",
    backgroundColor: "#1d1b34",
    // Lets you inspect the web view from Safari's Develop menu.
    webContentsDebuggingEnabled: true,
  },
};

export default config;
