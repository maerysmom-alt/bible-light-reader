import { useMemo } from "react";
import type { User } from "@supabase/supabase-js";
import { lovable } from "@/integrations/lovable-client";
import { toAppUser } from "@/lib/app-auth";

export function useAuth(): { user: User | null; ready: boolean } {
  const { data, isPending } = lovable.auth.useSession();
  const raw = data?.user;
  const user = useMemo(
    () => (raw ? toAppUser({ id: raw.id, email: raw.email, name: raw.name, image: raw.image }) : null),
    [raw?.id, raw?.email, raw?.name, raw?.image],
  );
  return { user, ready: !isPending };
}
