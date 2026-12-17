export const runtime = "nodejs";

export async function GET() {
  return Response.json({
    name: "MyWCSA GovApps API",
    organisation: "Western Cape Sports Association NPC",
    version: "v1",
    status: "online",
    endpoints: {
      health: "/api/v1/health",
      documentation: "/api/docs",
      watiWebhook: "POST /api/v1/integrations/wati/webhook/{token}",
    },
  }, { headers: { "Cache-Control": "no-store" } });
}
