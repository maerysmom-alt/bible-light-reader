import { useCallback, useEffect, useRef, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { isCommunityId, mergeMessages, syncCommunity, type CommunityMessage, type CommunitySnapshot } from "@/lib/community";

const SYNC_MS = 3000;
type State = Omit<CommunitySnapshot, "community"> & { community: CommunitySnapshot["community"] & { avatar: string | null } };

/** One member's view of a community: header, running session and the thread, refreshed while the screen is visible. */
export function useCommunity(id: string, userId: string | undefined) {
  const [state, setState] = useState<State | null>(null);
  const [missing, setMissing] = useState(false);
  const last = useRef<string | null>(null);
  const loaded = useRef(false);
  const run = useRef<() => Promise<void>>(async () => {});

  useEffect(() => {
    setState(null); setMissing(false); last.current = null; loaded.current = false;
    if (!userId) return;
    if (!isCommunityId(id)) { setMissing(true); return; }
    let active = true;
    let timer: ReturnType<typeof setTimeout>;
    const once = async () => {
      const first = !loaded.current;
      const snapshot = await syncCommunity(id, first ? null : last.current ?? new Date(0).toISOString());
      if (!active) return;
      if (!snapshot) { setMissing(true); setState(null); return; }
      loaded.current = true;
      const newest = snapshot.messages[snapshot.messages.length - 1];
      if (newest) last.current = newest.created_at;
      setMissing(false);
      setState((prev) => ({
        ...snapshot,
        community: { ...snapshot.community, avatar: first ? snapshot.community.avatar ?? null : prev?.community.avatar ?? null },
        messages: first ? snapshot.messages : mergeMessages(prev?.messages ?? [], snapshot.messages),
      }));
    };
    run.current = () => once().catch(() => {});
    const loop = async () => {
      if (!loaded.current || document.visibilityState === "visible") await once().catch(() => {});
      if (active) timer = setTimeout(() => void loop(), SYNC_MS);
    };
    void loop();
    const onVisible = () => { if (document.visibilityState === "visible") void run.current(); };
    document.addEventListener("visibilitychange", onVisible);
    return () => { active = false; clearTimeout(timer); document.removeEventListener("visibilitychange", onVisible); };
  }, [id, userId]);

  const add = (row: unknown) => {
    const message = row as CommunityMessage;
    setState((prev) => (prev ? { ...prev, messages: mergeMessages(prev.messages, [message]) } : prev));
  };
  const send = useCallback(async (kind: "text" | "prayer", body: string) => {
    const { data, error } = await supabase.rpc("post_community_message", { p_community: id, p_kind: kind, p_body: body });
    if (error) throw error;
    add(data);
  }, [id]);
  const sendVerse = useCallback(async (translation: string, book: number, chapter: number, verse: number) => {
    const { data, error } = await supabase.rpc("post_community_verse", { p_community: id, p_translation: translation, p_book: book, p_chapter: chapter, p_verse: verse });
    if (error) throw error;
    add(data);
  }, [id]);
  /** After editing the group, reload the header and picture from scratch. */
  const reload = useCallback(async () => { loaded.current = false; last.current = null; await run.current(); }, []);

  return { state, missing, send, sendVerse, reload };
}
