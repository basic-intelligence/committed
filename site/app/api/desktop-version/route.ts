import { latestDesktopVersion } from "@/lib/releases";

export async function GET() {
  const version = await latestDesktopVersion();
  return Response.json({ version }, {
    headers: { "Cache-Control": version ? "public, max-age=0, s-maxage=60" : "no-store" },
  });
}
