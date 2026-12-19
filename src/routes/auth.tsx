import { useCallback, useEffect, useRef, useState } from "react";
import { createFileRoute, Link, useNavigate, useRouter } from "@tanstack/react-router";
import { ArrowRight } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useI18n } from "@/i18n/I18nProvider";
import { lovable } from "@/integrations/lovable-client";
import { appAuth } from "@/lib/app-auth";
import { useAuth } from "@/hooks/useAuth";
import logo from "@/assets/bible-light-logo.png.asset.json";
import { clearAuthReturn, getAuthReturn, rememberAuthReturn, safeAuthReturn } from "@/lib/auth-return";

type AuthSearch = { redirect?: string; error?: string; error_description?: string };

export const Route = createFileRoute("/auth")({
  staticData: { sitemap: false },
  validateSearch: (search: Record<string, unknown>): AuthSearch => {
    const out: AuthSearch = {};
    const redirect = safeAuthReturn(search["redirect"]);
    if (redirect) out.redirect = redirect;
    const error = search["error"];
    if (typeof error === "string" && error) out.error = error.slice(0, 80);
    const description = search["error_description"];
    if (typeof description === "string" && description) out.error_description = description.slice(0, 300);
    return out;
  },
  head: () => ({
    meta: [
      { title: "Connexion — Bible Light" },
      { name: "description", content: "Connectez-vous pour synchroniser vos notes, favoris, surlignages et votre lecture." },
      { property: "og:title", content: "Connexion — Bible Light" },
      { property: "og:description", content: "Votre étude biblique synchronisée sur tous vos appareils." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
    ],
  }),
  component: AuthPage,
});

function AuthPage() {
  const { t, locale } = useI18n();
  const navigate = useNavigate();
  const router = useRouter();
  const { user } = useAuth();
  const { redirect, error, error_description } = Route.useSearch();
  const returnTarget = useRef<string | null>(null);
  const returnAfterSignIn = useCallback(async () => {
    const href = returnTarget.current ?? getAuthReturn(redirect);
    returnTarget.current = href;
    await navigate({ href, replace: true });
    clearAuthReturn();
  }, [navigate, redirect]);
  useEffect(() => { if (redirect) rememberAuthReturn(redirect); }, [redirect]);
  const [msg, setMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  // Sign-in, sign-up, passwords, e-mail codes and Google all run on the hosted secure pages.
  const settle = async (pending: Promise<{ error: Error | null }>) => {
    setBusy(true);
    setMsg(null);
    const result = await pending;
    setBusy(false);
    if (result.error !== null) { setMsg(t("auth.err_incomplete")); return; }
    await router.invalidate();
  };
  const options = () => ({ callbackURL: getAuthReturn(redirect), errorCallbackURL: "/auth", locale });

  if (user) return <SignedIn email={user.email ?? ""} onContinue={returnAfterSignIn} />;

  return (
    <main className="auth-page flex min-h-dvh w-full items-center overflow-x-hidden px-3 pb-[max(0.5rem,env(safe-area-inset-bottom))] pt-[max(0.5rem,env(safe-area-inset-top))] sm:px-8 lg:px-12">
      <section className="auth-shell mx-auto grid w-full min-w-0 max-w-6xl overflow-hidden lg:grid-cols-[1.03fr_1fr]">
        <div className="auth-welcome relative hidden min-h-[620px] min-w-0 flex-col p-14 lg:flex">
          <img src={logo.url} alt={t("app.name")} className="h-24 w-44 object-contain object-left" />
          <div className="my-auto max-w-md">
            <p className="font-sans text-5xl font-bold leading-[1.05] text-primary-foreground">{t("auth.welcome")}</p>
            <p className="mt-7 text-lg leading-8 text-primary-foreground/75">{t("auth.welcome_desc")}</p>
          </div>
          <p className="text-sm text-primary-foreground/60">© 2026 BIBLE LIGHT — {t("app.tagline")}</p>
        </div>

        <div className="flex min-w-0 flex-col justify-center bg-card px-4 py-4 sm:px-12 sm:py-8 lg:min-h-[620px] lg:px-16">
          <img src={logo.url} alt={t("app.name")} className="mx-auto mb-1.5 h-[clamp(2.75rem,8vh,4.5rem)] w-auto object-contain lg:hidden" />
          <div className="mx-auto w-full min-w-0 max-w-md">
            <h1 className="text-center font-sans text-2xl font-bold sm:text-3xl">{t("auth.signin")}</h1>
            <div className="mx-auto mt-1.5 h-1 w-14 rounded-full bg-gold sm:mt-3" />
            <p className="mt-4 text-center text-sm leading-6 text-muted-foreground">{t("auth.hosted_hint")}</p>
            {error ? (
              <p role="alert" className="mt-4 text-center text-sm text-destructive">
                {t("auth.err_incomplete")}{error_description ? ` ${error_description}` : ""}
              </p>
            ) : null}
            <Button
              type="button"
              disabled={busy}
              onClick={() => { void settle(lovable.auth.signIn(options())); }}
              className="mt-5 h-11 w-full rounded-md text-base font-semibold sm:h-12"
            >
              {busy ? t("common.loading") : t("auth.signin")}
            </Button>
            <Button
              type="button"
              variant="outline"
              disabled={busy}
              onClick={() => { void settle(lovable.auth.signUp(options())); }}
              className="mt-2 h-11 w-full bg-secondary text-base sm:h-12"
            >
              {t("auth.signup")}
            </Button>
            {msg ? <p role="status" className="mt-3 text-center text-sm text-muted-foreground">{msg}</p> : null}
            <Button type="button" variant="outline" asChild className="mt-4 h-10 w-full whitespace-normal border-gold/60 py-1.5 text-gold sm:h-11">
              <Link to="/">{t("auth.without_account")} <ArrowRight aria-hidden="true" /></Link>
            </Button>
            <p className="mt-[clamp(0.4rem,1.5vh,1.25rem)] text-center text-xs leading-4 text-muted-foreground">
              {t("auth.terms_prefix")} <Link to="/confidentialite" className="text-gold hover:underline">{t("auth.terms_link")}</Link>.
            </p>
          </div>
        </div>
      </section>
    </main>
  );
}

function SignedIn({ email, onContinue }: { email: string; onContinue: () => Promise<void> }) {
  const { t } = useI18n();
  return (
    <main className="auth-page grid min-h-dvh place-items-center px-4">
      <section className="auth-verify-card w-full max-w-md p-8 text-center">
        <img src={logo.url} alt={t("app.name")} className="mx-auto h-24 w-40 object-contain" />
        <p className="mt-4 text-sm text-muted-foreground">{email}</p>
        <Button onClick={() => void onContinue()} className="mt-6 w-full">{t("auth.continue")}</Button>
        <Button variant="ghost" onClick={() => appAuth.signOut()} className="mt-2 w-full">{t("auth.signout")}</Button>
      </section>
    </main>
  );
}
