import { getRequest } from "@tanstack/react-start/server";

/** Returns the signed-in user id for the current request, or null when signed out. */
export async function getOptionalUserId(): Promise<string | null> {
  const request = getRequest();
  if (!request) return null;
  const { authenticateRequest } = await import("@/integrations/supabase/auth-factory.server");
  const authed = await authenticateRequest(request).catch(() => null);
  return authed?.userId ?? null;
}
