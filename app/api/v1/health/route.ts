export const runtime = "nodejs";

export async function GET() {
  return Response.json({
    status: "ok",
    service: "MyWCSA GovApps API",
    version: "v1",
    timestamp: new Date().toISOString(),
  }, { headers: { "Cache-Control": "no-store" } });
}
