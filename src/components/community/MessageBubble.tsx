import { HandHeart } from "lucide-react";
import { UserAvatar } from "@/components/profile/UserAvatar";
import { useI18n } from "@/i18n/I18nProvider";
import { refLabel, stripTags, type Book } from "@/lib/bible";
import { parseVerseRef, type CommunityMessage } from "@/lib/community";

/** One message of the thread: plain text, a prayer request or a verse quoted from the stored Bible. */
export function MessageBubble({ message, mine, books }: { message: CommunityMessage; mine: boolean; books: Book[] | undefined }) {
  const { t, locale } = useI18n();
  const verse = message.kind === "verse" ? parseVerseRef(message.ref) : null;
  const time = new Date(message.created_at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
  const tone = message.kind === "prayer" ? "border border-gold bg-gold/10 text-foreground"
    : message.kind === "verse" ? "border border-border bg-card text-foreground"
    : mine ? "bg-primary text-primary-foreground" : "bg-muted text-foreground";
  return (
    <article className={`flex items-end gap-2 ${mine ? "flex-row-reverse" : ""}`}>
      {!mine && <UserAvatar src={message.avatar_url} name={message.display_name} />}
      <div className={`min-w-0 max-w-[80%] rounded-2xl px-3 py-2 text-left ${tone}`}>
        {!mine && <p className="truncate text-xs font-bold text-gold">{message.display_name}</p>}
        {message.kind === "prayer" && <p className="flex items-center gap-1 text-xs font-semibold text-gold"><HandHeart className="size-3.5" />{t("community.prayer")}</p>}
        {verse ? (
          <>
            <p className="scripture whitespace-pre-wrap break-words">{stripTags(message.body)}</p>
            <p className="mt-1 text-xs font-semibold text-gold">{refLabel(books, verse.book, verse.chapter, verse.verse, locale)} · {verse.translation.toUpperCase()}</p>
          </>
        ) : <p className="whitespace-pre-wrap break-words">{message.body}</p>}
        <time dateTime={message.created_at} className="mt-0.5 block text-right text-[11px] opacity-70">{time}</time>
      </div>
    </article>
  );
}
