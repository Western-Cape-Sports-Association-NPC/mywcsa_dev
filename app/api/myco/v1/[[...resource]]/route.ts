import { NextRequest, NextResponse } from "next/server";
import { timingSafeEqual } from "node:crypto";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const headers = { "Cache-Control": "no-store, private", "Vary": "Authorization" };

function authorised(request: NextRequest): boolean {
  const expected = process.env.MYCO_GOVAPPS_API_KEY?.trim();
  const supplied = request.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1]?.trim();
  if (!expected || !supplied) return false;
  const a = Buffer.from(expected);
  const b = Buffer.from(supplied);
  return a.length === b.length && timingSafeEqual(a, b);
}

function json(body: unknown, status = 200) {
  return NextResponse.json(body, { status, headers });
}

export async function GET(request: NextRequest, context: { params: Promise<{ resource?: string[] }> }) {
  if (!authorised(request)) return json({ ok: false, error: "Unauthorised" }, 401);

  const { resource = [] } = await context.params;
  const key = resource.join("/").toLowerCase();

  if (!key) {
    return json({
      service: "MyWCSA GovApps API",
      version: "v1",
      status: "online",
      description: "A permission-controlled integration interface for approved WCSA information.",
      endpoints: [
        { method: "GET", path: "/api/myco/v1/organisation", access: "integration" },
        { method: "GET", path: "/api/myco/v1/capabilities", access: "integration" }
      ],
      note: "Only the listed read-only resources are enabled. Operational records and write actions are not exposed by this initial release."
    });
  }

  if (key === "organisation") {
    return json({
      organisation: {
        legal_name: "Western Cape Sports Association NPC",
        abbreviation: "WCSA",
        registration_number: "2026/693831/08",
        website: "https://wcsports.co.za",
        govapps_url: "https://govapps.wcsports.co.za",
        public_email: "enquiries@wcsports.co.za",
        public_telephone: "+27 21 869 9021",
        public_address: "7 Bree Street, Touchstone House, Cape Town, South Africa",
        slogan: "United. Empowered. Excelling"
      },
      source: "WCSA public organisational profile",
      last_updated: "2026-12-18"
    });
  }

  if (key === "capabilities") {
    return json({
      read: ["organisation_profile", "enabled_api_capabilities"],
      write: [],
      restricted: [
        "staff_personal_records",
        "payroll_and_banking",
        "medical_and_wellness_records",
        "authentication_credentials",
        "disciplinary_and_hr_records",
        "student_or_youth_personal_records"
      ],
      policy: "No personal, confidential, or operational record access is enabled in this initial integration."
    });
  }

  return json({ ok: false, error: "Resource not found" }, 404);
}

export async function POST() {
  return json({ ok: false, error: "Write operations are disabled for this integration." }, 405);
}

export async function PUT() {
  return json({ ok: false, error: "Write operations are disabled for this integration." }, 405);
}

export async function DELETE() {
  return json({ ok: false, error: "Write operations are disabled for this integration." }, 405);
}
