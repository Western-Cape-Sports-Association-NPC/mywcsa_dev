import "server-only";
import { createHash, randomBytes } from "node:crypto";
import { supabaseConfig } from "@/lib/ams/supabase";

export const MCP_SCOPES = ["govapps.read", "govapps.write"] as const;
export function randomOpaqueToken(bytes = 32) { return randomBytes(bytes).toString("base64url"); }
export function sha256(value: string) { return createHash("sha256").update(value).digest("hex"); }
export function challengeS256(verifier: string) { return createHash("sha256").update(verifier).digest("base64url"); }
export async function db<T>(path: string, init: RequestInit = {}): Promise<T> {
  const c = supabaseConfig();
  const response = await fetch(c.origin + "/rest/v1/" + path, {
    ...init,
    headers: { apikey: c.secret, Authorization: "Bearer " + c.secret, "Content-Type": "application/json", ...(init.headers || {}) },
    cache: "no-store",
    redirect: "error",
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error("MCP authorization storage unavailable (" + response.status + ").");
  if (response.status === 204) return undefined as T;
  return await response.json() as T;
}
export async function rpc<T>(name: string, args: Record<string, unknown>): Promise<T> {
  return db<T>("rpc/" + name, { method: "POST", body: JSON.stringify(args) });
}
export function publicOrigin(request: Request) {
  const configured = process.env.AUTH_URL || process.env.NEXTAUTH_URL;
  if (configured) return new URL(configured).origin;
  return new URL(request.url).origin;
}
export function validRedirectUri(value: string) {
  try {
    const url = new URL(value);
    return url.protocol === "https:" || (url.protocol === "http:" && ["127.0.0.1", "localhost", "[::1]"].includes(url.hostname));
  } catch { return false; }
}
