export const runtime = "nodejs";

const openapi = {
  openapi: "3.1.0",
  info: {
    title: "MyWCSA GovApps API",
    version: "1.0.0",
    description: "Central API for Western Cape Sports Association NPC digital services.",
  },
  servers: [{ url: "https://govapps.wcsports.co.za" }],
  paths: {
    "/api": {
      get: {
        summary: "API index",
        responses: { "200": { description: "API information" } },
      },
    },
    "/api/v1/health": {
      get: {
        summary: "Health check",
        responses: { "200": { description: "API is online" } },
      },
    },
    "/api/v1/integrations/wati/webhook/{token}": {
      post: {
        summary: "Receive and securely store Wati webhook events for KonnectHub",
        parameters: [{
          name: "token",
          in: "path",
          required: true,
          schema: { type: "string" },
          description: "Secret webhook token supplied by WCSA.",
        }],
        requestBody: {
          required: true,
          content: { "application/json": { schema: { type: "object", additionalProperties: true } } },
        },
        responses: {
          "200": { description: "Event accepted and stored (duplicate-safe)" },
          "401": { description: "Invalid webhook token" },
          "400": { description: "Invalid payload" },
          "503": { description: "Storage unavailable; sender should retry" },
        },
      },
    },
  },
};

export async function GET() {
  return Response.json(openapi, {
    headers: { "Cache-Control": "public, max-age=300" },
  });
}
