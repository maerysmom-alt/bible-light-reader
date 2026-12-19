import type { User } from "@supabase/supabase-js";
import { supabase } from "@/integrations/supabase/client";
import { isBundledApp } from "./mobile-app";
import { PROJECTION_PUBLIC_ORIGIN } from "./projection-remote";

export type CommunityRole = "owner" | "moderator" | "member";
export type SessionKind = "voice" | "live";
export type CommunitySession = {
  id: string; kind: SessionKind; code: string; room_id: string;
  started_by: string; started_by_name: string; started_at: string; people: number;
};
export type CommunityMessage = {
  id: string; user_id: string; display_name: string; avatar_url: string | null;
  kind: "text" | "prayer" | "verse"; body: string; ref: string | null; created_at: string;
};
export type CommunityInfo = { id: string; name: string; description: string; avatar?: string | null; invite_code: string; owner_id: string };
export type CommunitySummary = {
  id: string; name: string; avatar: string | null; role: CommunityRole; members: number;
  session: CommunitySession | null;
  last: { kind: CommunityMessage["kind"]; body: string; display_name: string; created_at: string } | null;
};
export type IncomingSession = { community_id: string; name: string; avatar: string | null; session: CommunitySession };
export type CommunityMember = { user_id: string; role: CommunityRole; display_name: string; avatar_url: string | null; joined_at: string };
export type CommunitySnapshot = { community: CommunityInfo; role: CommunityRole; members: number; session: CommunitySession | null; messages: CommunityMessage[] };
export type InvitePreview = { name: string; description: string; avatar: string | null; members: number; joined_id: string | null };
export type MemberAction = "promote" | "demote" | "remove";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const isCommunityId = (value: string) => UUID.test(value);

/** Only the creator and the moderators may start a voice discussion or a live service. */
export function canModerate(role: CommunityRole | null | undefined) {
  return role === "owner" || role === "moderator";
}

/** What one member may do to another: the creator names moderators, moderators only remove ordinary members. */
export function memberActions(mine: CommunityRole, theirs: CommunityRole, isSelf: boolean): MemberAction[] {
  if (isSelf || theirs === "owner") return [];
  if (mine === "owner") return [theirs === "moderator" ? "demote" : "promote", "remove"];
  if (mine === "moderator" && theirs === "member") return ["remove"];
  return [];
}

/** The session to ring for: one the person has not answered or ignored yet, and is not already inside. */
export function nextRing(list: IncomingSession[], handled: ReadonlySet<string>, pathname: string): IncomingSession | null {
  for (const item of list) {
    if (handled.has(item.session.id)) continue;
    const code = encodeURIComponent(item.session.code);
    if (pathname === `/appels/${code}` || pathname === `/live/${code}`) continue;
    return item;
  }
  return null;
}

/** Keeps the thread in time order without duplicates, bounded so a long-open screen stays light. */
export function mergeMessages(current: CommunityMessage[], incoming: CommunityMessage[], max = 300): CommunityMessage[] {
  if (!incoming.length) return current;
  const byId = new Map(current.map((m) => [m.id, m]));
  for (const m of incoming) byId.set(m.id, m);
  return [...byId.values()].sort((a, b) => a.created_at.localeCompare(b.created_at) || a.id.localeCompare(b.id)).slice(-max);
}

/** Verse messages carry "book.chapter.verse.translation". */
export function parseVerseRef(ref: string | null) {
  const m = ref?.match(/^(\d+)\.(\d+)\.(\d+)\.(.+)$/);
  if (!m) return null;
  return { book: Number(m[1]), chapter: Number(m[2]), verse: Number(m[3]), translation: m[4] ?? "" };
}

export function inviteUrl(code: string, origin: string) {
  return new URL(`/communaute/rejoindre/${encodeURIComponent(code)}`, origin).href;
}

/** The web shares its own address; installed apps share the hosted site, since their local address opens nowhere else. */
export function communityInviteUrl(code: string) {
  return inviteUrl(code, isBundledApp || typeof window === "undefined" ? PROJECTION_PUBLIC_ORIGIN : window.location.origin);
}

export function userAvatar(user: Pick<User, "user_metadata"> | null | undefined) {
  const meta = user?.user_metadata ?? {};
  const pic = String(meta["avatar_url"] ?? meta["picture"] ?? "");
  return /^https:\/\//.test(pic) && pic.length <= 500 ? pic : "";
}

/** Shrinks a chosen picture to a small square so the group image travels with the group itself. */
export async function imageToAvatar(file: File, size = 128): Promise<string> {
  const bitmap = await createImageBitmap(file);
  const side = Math.min(bitmap.width, bitmap.height);
  const canvas = document.createElement("canvas");
  canvas.width = size; canvas.height = size;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas");
  ctx.drawImage(bitmap, (bitmap.width - side) / 2, (bitmap.height - side) / 2, side, side, 0, 0, size, size);
  bitmap.close();
  return canvas.toDataURL("image/jpeg", 0.82);
}

export async function listMyCommunities(): Promise<CommunitySummary[]> {
  const { data, error } = await supabase.rpc("my_communities");
  if (error) throw error;
  return (data ?? []) as unknown as CommunitySummary[];
}

export async function listIncomingSessions(): Promise<IncomingSession[]> {
  const { data, error } = await supabase.rpc("community_incoming");
  if (error) throw error;
  return (data ?? []) as unknown as IncomingSession[];
}

export async function syncCommunity(id: string, after: string | null): Promise<CommunitySnapshot | null> {
  // The first refresh sends no date; the generated argument type does not describe that case.
  const { data, error } = await supabase.rpc("community_sync", { p_community: id, p_after: after as unknown as string });
  if (error) throw error;
  return data as unknown as CommunitySnapshot | null;
}

export async function listCommunityMembers(id: string): Promise<CommunityMember[]> {
  const { data, error } = await supabase.from("community_members").select("user_id, role, display_name, avatar_url, joined_at")
    .eq("community_id", id).order("joined_at").limit(1000);
  if (error) throw error;
  const rank: Record<string, number> = { owner: 0, moderator: 1, member: 2 };
  return (data as CommunityMember[]).sort((a, b) => (rank[a.role] ?? 3) - (rank[b.role] ?? 3));
}
