import type { MetadataRoute } from "next";

/**
 * Installable web app: Safari's "Add to Home Screen" on iPad and
 * "Add to Dock" on Mac open SignSpeak in its own window, straight to the
 * camera studio.
 */
export default function manifest(): MetadataRoute.Manifest {
  return {
    id: "/",
    name: "SignSpeak — ASL to spoken English",
    short_name: "SignSpeak",
    description:
      "Sign in American Sign Language on camera, read it in English, and hear it spoken.",
    start_url: "/demo",
    scope: "/",
    display: "standalone",
    orientation: "any",
    background_color: "#1d1b34",
    theme_color: "#1d1b34",
    categories: ["accessibility", "education", "utilities"],
    icons: [
      { src: "/icons/icon-192.png", sizes: "192x192", type: "image/png" },
      { src: "/icons/icon-512.png", sizes: "512x512", type: "image/png" },
      {
        src: "/icons/maskable-512.png",
        sizes: "512x512",
        type: "image/png",
        purpose: "maskable",
      },
    ],
  };
}
