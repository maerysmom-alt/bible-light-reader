import type { User } from "@supabase/supabase-js";
import { lovable } from "@/integrations/lovable-client";
import { getCloudAccessToken } from "@/integrations/supabase/auth-factory";

/** Session user as Lovable Auth returns it; only `id` is always set. */
export type SessionUser = { id: string; email?: string | undefined; name?: string | undefined; image?: string | null | undefined };
export type AuthEvent = "SIGNED_IN" | "SIGNED_OUT";
type Listener = (event: AuthEvent) => void;

/** Maps the Lovable Auth user to the user shape the app's screens already read (id, email, profile metadata). */
export function toAppUser(user: SessionUser): User {
  const metadata: Record<string, string> = {};
  if (user.name) { metadata["display_name"] = user.name; metadata["full_name"] = user.name; }
  if (user.image) { metadata["avatar_url"] = user.image; metadata["picture"] = user.image; }
  return { id: user.id, email: user.email, user_metadata: metadata, app_metadata: {}, aud: "authenticated", created_at: "" } as User;
}

let known: User | null | undefined;
const listeners = new Set<Listener>();

/** Called by the root once the reactive session settles; notifies data sync when the account changes. */
export function setKnownUser(user: SessionUser | null) {
  const previous = known;
  known = user ? toAppUser(user) : null;
  if (previous === undefined || previous?.id === known?.id) return;
  const event: AuthEvent = known ? "SIGNED_IN" : "SIGNED_OUT";
  listeners.forEach((listener) => listener(event));
}

async function currentUser(): Promise<User | null> {
  if (typeof window === "undefined") return null;
  if (known !== undefined) return known;
  const result = await lovable.auth.getSession();
  return result.error || !result.data ? null : toAppUser(result.data.user);
}

/** Single browser entry point for "who is signed in"; sign-in itself happens on the hosted pages. */
export const appAuth = {
  async getSession(): Promise<{ data: { session: { access_token: string; user: User } | null } }> {
    const user = await currentUser();
    if (!user) return { data: { session: null } };
    const token = await getCloudAccessToken().catch(() => null);
    return { data: { session: { access_token: token ?? "", user } } };
  },
  onAuthStateChange(listener: Listener) {
    listeners.add(listener);
    return { data: { subscription: { unsubscribe: () => { listeners.delete(listener); } } } };
  },
  signOut() {
    return lovable.auth.signOut({ callbackURL: "/" });
  },
};
