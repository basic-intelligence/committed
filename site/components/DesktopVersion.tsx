"use client";

import { createContext, useContext, useEffect, useState, type ReactNode } from "react";

const DesktopVersion = createContext<string | null>(null);
export const useDesktopVersion = () => useContext(DesktopVersion);

// Keep the download links in static HTML. All placements share one optional
// lookup, including when a visitor returns to a tab after a release.
export function DesktopVersionProvider({ children }: { children: ReactNode }) {
  const [version, setVersion] = useState<string | null>(null);

  useEffect(() => {
    let controller: AbortController | undefined;
    async function refresh() {
      controller?.abort();
      controller = new AbortController();
      const { signal } = controller;
      try {
        const response = await fetch("/api/desktop-version", { signal });
        const data = response.ok ? await response.json() : null;
        if (!signal.aborted) setVersion(typeof data?.version === "string" ? data.version : null);
      } catch {
        if (!signal.aborted) setVersion(null);
      }
    }
    const onVisibilityChange = () => { if (!document.hidden) refresh(); };
    refresh();
    document.addEventListener("visibilitychange", onVisibilityChange);
    return () => {
      controller?.abort();
      document.removeEventListener("visibilitychange", onVisibilityChange);
    };
  }, []);

  return <DesktopVersion.Provider value={version}>{children}</DesktopVersion.Provider>;
}
