/** Custom Android deep link that returns directly to MainActivity after Chrome OAuth. */
export const ANDROID_OAUTH_REDIRECT = "app.biblelight.app://auth";
export const OAUTH_CALLBACK_EVENT = "biblelight:oauth-callback";

export type OAuthCallbackPayload =
  | { kind: "code"; code: string }
  | { kind: "tokens"; accessToken: string; refreshToken: string }
  | { kind: "error"; message: string };

declare global {
  interface Window {
    __biblelightOAuthCallback?: string;
  }
}

type OAuthBrowserBridge = {
  Plugins?: {
    OAuthBrowser?: {
      openUrl?: (opts: { url: string }) => Promise<void>;
    };
  };
};

export function getGoogleRedirectTo(mobile: boolean, origin?: string): string {
  if (mobile) return ANDROID_OAUTH_REDIRECT;
  const base = origin ?? (typeof window !== "undefined" ? window.location.origin : "");
  return `${base.replace(/\/$/, "")}/auth`;
}

/** Extracts PKCE code, implicit tokens, or OAuth error from a web or deep-link callback URL. */
export function parseOAuthCallbackUrl(rawUrl: string): OAuthCallbackPayload | null {
  if (!rawUrl) return null;
  try {
    const parsed = new URL(rawUrl);
    const query = parsed.searchParams;
    const hash = new URLSearchParams(parsed.hash.startsWith("#") ? parsed.hash.slice(1) : parsed.hash);

    const error = query.get("error_description") || hash.get("error_description") || query.get("error") || hash.get("error");
    if (error) return { kind: "error", message: error };

    const code = query.get("code") || hash.get("code");
    if (code) return { kind: "code", code };

    const accessToken = hash.get("access_token") || query.get("access_token");
    const refreshToken = hash.get("refresh_token") || query.get("refresh_token");
    if (accessToken && refreshToken) {
      return { kind: "tokens", accessToken, refreshToken };
    }
    return null;
  } catch {
    return null;
  }
}

/** Opens the Google OAuth URL in Android's system browser (Chrome) so Android redirects back via deep link. */
export async function openOAuthInSystemBrowser(url: string): Promise<void> {
  const cap = typeof window !== "undefined" ? (window as Window & { Capacitor?: OAuthBrowserBridge }).Capacitor : undefined;
  const plugin = cap?.Plugins?.OAuthBrowser;
  if (plugin?.openUrl) {
    await plugin.openUrl({ url });
    return;
  }
  window.location.assign(url);
}

/**
 * Native deep-link sign-in belonged to the previous account system. Sign-in now runs on the
 * hosted Lovable Auth pages, so a deep-link callback can no longer create a session here.
 */
export async function completeOAuthCallback(rawUrl: string): Promise<{ ok: boolean; error?: string }> {
  const payload = parseOAuthCallbackUrl(rawUrl);
  if (payload?.kind === "error") return { ok: false, error: payload.message };
  return { ok: false };
}

/** Reads and clears any deep-link callback URL buffered before the web app finished mounting. */
export function consumePendingOAuthCallback(): string | null {
  if (typeof window === "undefined") return null;
  const pending = window.__biblelightOAuthCallback;
  if (!pending) return null;
  delete window.__biblelightOAuthCallback;
  return pending;
}