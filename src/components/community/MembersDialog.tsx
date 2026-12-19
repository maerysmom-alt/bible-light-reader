import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { LoaderCircle, MoreVertical } from "lucide-react";
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from "@/components/ui/alert-dialog";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { UserAvatar } from "@/components/profile/UserAvatar";
import { useI18n } from "@/i18n/I18nProvider";
import { supabase } from "@/integrations/supabase/client";
import { listCommunityMembers, memberActions, type CommunityMember, type CommunityRole, type MemberAction } from "@/lib/community";

/** Everyone in the group, with the creator's and moderators' controls. */
export function MembersDialog({ open, onOpenChange, communityId, myRole, myId }: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  communityId: string;
  myRole: CommunityRole;
  myId: string;
}) {
  const { t } = useI18n();
  const qc = useQueryClient();
  const [removing, setRemoving] = useState<CommunityMember | null>(null);
  const members = useQuery({ queryKey: ["community-members", communityId], enabled: open, queryFn: () => listCommunityMembers(communityId) });
  const act = async (userId: string, action: MemberAction) => {
    await supabase.rpc("manage_community_member", { p_community: communityId, p_user: userId, p_action: action });
    void qc.invalidateQueries({ queryKey: ["community-members", communityId] });
  };
  return (
    <>
      <Dialog open={open} onOpenChange={onOpenChange}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{t("community.membersTitle")}</DialogTitle>
            <DialogDescription>{t("community.members").replace("{n}", String(members.data?.length ?? 0))}</DialogDescription>
          </DialogHeader>
          {members.isLoading ? <LoaderCircle className="mx-auto animate-spin" /> : (
            <ul className="grid max-h-[60vh] gap-1 overflow-y-auto">
              {(members.data ?? []).map((m) => {
                const actions = memberActions(myRole, m.role, m.user_id === myId);
                return (
                  <li key={m.user_id} className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-3 rounded-lg px-1 py-2">
                    <UserAvatar src={m.avatar_url} name={m.display_name} />
                    <span className="min-w-0">
                      <span className="block truncate font-medium">{m.display_name}{m.user_id === myId ? ` (${t("call.you")})` : ""}</span>
                      {m.role !== "member" && <span className="block text-xs text-gold">{t(m.role === "owner" ? "community.owner" : "community.moderator")}</span>}
                    </span>
                    {actions.length > 0 && (
                      <DropdownMenu>
                        <DropdownMenuTrigger asChild>
                          <Button size="icon" variant="ghost" aria-label={t("call.actions").replace("{name}", m.display_name)}><MoreVertical /></Button>
                        </DropdownMenuTrigger>
                        <DropdownMenuContent align="end">
                          {actions.includes("promote") && <DropdownMenuItem onSelect={() => void act(m.user_id, "promote")}>{t("community.promote")}</DropdownMenuItem>}
                          {actions.includes("demote") && <DropdownMenuItem onSelect={() => void act(m.user_id, "demote")}>{t("community.demote")}</DropdownMenuItem>}
                          {actions.includes("remove") && <DropdownMenuItem className="text-destructive" onSelect={() => setRemoving(m)}>{t("community.remove")}</DropdownMenuItem>}
                        </DropdownMenuContent>
                      </DropdownMenu>
                    )}
                  </li>
                );
              })}
            </ul>
          )}
        </DialogContent>
      </Dialog>
      <AlertDialog open={Boolean(removing)} onOpenChange={(next) => { if (!next) setRemoving(null); }}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t("community.remove")}</AlertDialogTitle>
            <AlertDialogDescription>{t("community.removeConfirm").replace("{name}", removing?.display_name ?? "")}</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>{t("call.cancel")}</AlertDialogCancel>
            <AlertDialogAction onClick={() => { if (removing) void act(removing.user_id, "remove"); setRemoving(null); }}>{t("community.remove")}</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </>
  );
}
