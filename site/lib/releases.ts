const RELEASES = "https://github.com/basic-intelligence/commit-standings-releases/releases";
export const RELEASES_URL = `${RELEASES}/latest`;
export const DOWNLOAD_URL = `${RELEASES_URL}/download/Committed.dmg`;
export const WINDOWS_DOWNLOAD_URL = `${RELEASES_URL}/download/Committed-Setup.exe`;
export const IPHONE_DOWNLOAD_URL = "https://apps.apple.com/app/id6831797452";

// Both installers ship on one release. Read GitHub's first redirect without
// following it, downloading an asset, or depending on authenticated API access.
export async function latestDesktopVersion(request = fetch): Promise<string | null> {
  try {
    const response = await request(RELEASES_URL, {
      method: "HEAD",
      redirect: "manual",
      cache: "no-store",
      signal: AbortSignal.timeout(3000),
    });
    const location = response.headers.get("location");
    if (response.status !== 302 || !location) return null;
    const url = new URL(location, RELEASES_URL);
    const prefix = `${RELEASES}/tag/`;
    if (!url.href.startsWith(prefix)) return null;
    const tag = url.href.slice(prefix.length);
    return /^v\d+\.\d+\.\d+$/.test(tag) ? tag : null;
  } catch {
    return null;
  }
}
