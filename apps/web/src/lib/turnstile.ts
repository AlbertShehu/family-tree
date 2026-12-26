import type { TranslationKey } from '@family-tree/shared';

/** Vetëm pjesa e Turnstile që përdorim. */
interface Turnstile {
  render: (
    container: HTMLElement,
    options: {
      sitekey: string;
      theme: 'light';
      size: 'flexible';
      retry: 'never';
      'response-field': false;
      callback: (token: string) => void;
      'error-callback': () => true;
      'unsupported-callback': () => void;
    },
  ) => string;
  remove: (widgetId: string) => void;
}

declare global {
  interface Window {
    turnstile?: Turnstile;
  }
}

const SCRIPT_URL = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

/** Pa këtë çelës kontrolli është i fikur, si në zhvillimin lokal. */
const siteKey = import.meta.env.VITE_TURNSTILE_SITE_KEY?.trim();

export type CaptchaResult =
  { token: string | undefined; error?: never } | { token?: never; error: TranslationKey };

let loading: Promise<Turnstile> | undefined;

function loadTurnstile() {
  loading ??= new Promise<Turnstile>((resolve, reject) => {
    const script = document.createElement('script');
    const fail = () => {
      // Prova tjetër e ngarkon nga e para
      script.remove();
      loading = undefined;
      reject(new Error('Turnstile nuk u ngarkua'));
    };
    script.src = SCRIPT_URL;
    script.onload = () => (window.turnstile ? resolve(window.turnstile) : fail());
    script.onerror = fail;
    document.head.append(script);
  });
  return loading;
}

/** Ngarkon skriptin që në hapjen e faqes, që dërgimi të mos presë. */
export function prepareCaptcha() {
  if (siteKey) {
    // Nëse dështon, ngarkohet përsëri kur dërgohet formulari
    loadTurnstile().catch(() => {});
  }
}

/**
 * Kontrollon që po vepron një njeri dhe kthen një token. Token-i vlen një herë dhe pesë minuta,
 * prandaj merret i ri për çdo dërgim dhe nuk ruhet.
 */
export async function solveCaptcha(container: HTMLElement): Promise<CaptchaResult> {
  if (!siteKey) {
    return { token: undefined };
  }

  let turnstile: Turnstile;
  try {
    turnstile = await loadTurnstile();
  } catch {
    return { error: 'errors.captcha_unavailable' };
  }

  // Një element i ri çdo herë: kur mbyllet faqja, React e heq bashkë me container-in
  const box = document.createElement('div');
  container.replaceChildren(box);

  let widgetId = '';
  const result = await new Promise<CaptchaResult>((resolve) => {
    const fail = () => resolve({ error: 'errors.captcha_failed' });
    widgetId = turnstile.render(box, {
      sitekey: siteKey,
      theme: 'light',
      size: 'flexible',
      retry: 'never',
      'response-field': false,
      callback: (token) => resolve({ token }),
      'error-callback': () => {
        fail();
        return true;
      },
      'unsupported-callback': fail,
    });
  });

  turnstile.remove(widgetId);
  box.remove();
  return result;
}
