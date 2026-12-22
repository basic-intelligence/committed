import assert from "node:assert/strict";
import { test } from "node:test";
import { DOWNLOAD_URL, IPHONE_DOWNLOAD_URL, RELEASES_URL, WINDOWS_DOWNLOAD_URL, latestDesktopVersion } from "./releases.ts";

const releases = "https://github.com/basic-intelligence/commit-standings-releases/releases";

test("download URLs stay independent of the displayed release", () => {
  assert.equal(RELEASES_URL, `${releases}/latest`);
  assert.equal(DOWNLOAD_URL, `${releases}/latest/download/Committed.dmg`);
  assert.equal(WINDOWS_DOWNLOAD_URL, `${releases}/latest/download/Committed-Setup.exe`);
  assert.equal(IPHONE_DOWNLOAD_URL, "https://apps.apple.com/app/id6831797452");
});

test("reads the latest stable redirect on each lookup without fetching the release body", async () => {
  for (const tag of ["v0.1.54", "v1.20.105"]) {
    const version = await latestDesktopVersion(async (url, options) => {
      assert.equal(url, RELEASES_URL);
      assert.equal(options.method, "HEAD");
      assert.equal(options.redirect, "manual");
      assert.equal(options.cache, "no-store");
      assert.ok(options.signal instanceof AbortSignal);
      return Response.redirect(`${releases}/tag/${tag}`);
    });
    assert.equal(version, tag);
  }
});

test("omits the version for unexpected redirects, missing headers, and failed requests", async () => {
  for (const response of [
    Response.redirect("https://github.com/other/repo/releases/tag/v2.0.0"),
    Response.redirect(`${releases}/tag/v1.2.3-rc.1`),
    Response.redirect(`${releases}/tag/v1.2.3/extra`),
    Response.redirect(`${releases}/tag/unknown`),
    new Response(null, { status: 302 }),
    new Response(null, { status: 503 }),
  ]) {
    assert.equal(await latestDesktopVersion(async () => response), null);
  }
  assert.equal(await latestDesktopVersion(async () => { throw new Error("timeout"); }), null);
});
