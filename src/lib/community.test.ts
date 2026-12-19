import { describe, expect, it } from "vitest";
import { canModerate, inviteUrl, memberActions, mergeMessages, nextRing, parseVerseRef, type CommunityMessage, type IncomingSession } from "./community";

const incoming = (id: string, code: string): IncomingSession => ({
  community_id: "c", name: "Assemblée", avatar: null,
  session: { id, kind: "voice", code, room_id: "r", started_by: "u", started_by_name: "Paul", started_at: "", people: 1 },
});
const message = (id: string, at: string): CommunityMessage => ({ id, user_id: "u", display_name: "Paul", avatar_url: null, kind: "text", body: id, ref: null, created_at: at });

describe("community rules", () => {
  it("lets only the creator and moderators start a session", () => {
    expect(canModerate("owner")).toBe(true);
    expect(canModerate("moderator")).toBe(true);
    expect(canModerate("member")).toBe(false);
    expect(canModerate(null)).toBe(false);
  });

  it("lets the creator name moderators and moderators remove ordinary members only", () => {
    expect(memberActions("owner", "member", false)).toEqual(["promote", "remove"]);
    expect(memberActions("owner", "moderator", false)).toEqual(["demote", "remove"]);
    expect(memberActions("moderator", "member", false)).toEqual(["remove"]);
    expect(memberActions("moderator", "moderator", false)).toEqual([]);
    expect(memberActions("moderator", "owner", false)).toEqual([]);
    expect(memberActions("member", "member", false)).toEqual([]);
    expect(memberActions("owner", "owner", true)).toEqual([]);
  });

  it("rings once per session and never for the room already open", () => {
    const list = [incoming("s1", "ABC123"), incoming("s2", "LGT-9F")];
    expect(nextRing(list, new Set(), "/communaute")?.session.id).toBe("s1");
    expect(nextRing(list, new Set(["s1"]), "/communaute")?.session.id).toBe("s2");
    expect(nextRing(list, new Set(), "/appels/ABC123")?.session.id).toBe("s2");
    expect(nextRing(list, new Set(["s1"]), "/live/LGT-9F")).toBeNull();
    expect(nextRing([], new Set(), "/")).toBeNull();
  });

  it("builds the invitation link on the address it is given", () => {
    expect(inviteUrl("abc123", "https://example.org")).toBe("https://example.org/communaute/rejoindre/abc123");
  });

  it("keeps the thread ordered and without duplicates", () => {
    const merged = mergeMessages([message("a", "2026-01-01T10:00:00Z")], [message("c", "2026-01-01T10:02:00Z"), message("a", "2026-01-01T10:00:00Z"), message("b", "2026-01-01T10:01:00Z")]);
    expect(merged.map((m) => m.id)).toEqual(["a", "b", "c"]);
    expect(mergeMessages(merged, [message("d", "2026-01-01T10:03:00Z")], 2).map((m) => m.id)).toEqual(["c", "d"]);
  });

  it("reads a shared verse reference", () => {
    expect(parseVerseRef("43.3.16.ls1910")).toEqual({ book: 43, chapter: 3, verse: 16, translation: "ls1910" });
    expect(parseVerseRef("Jean 3:16")).toBeNull();
    expect(parseVerseRef(null)).toBeNull();
  });
});
