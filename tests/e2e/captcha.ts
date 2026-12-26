import type { BrowserContext, Page } from '@playwright/test';

export const TURNSTILE_ORIGIN = 'https://challenges.cloudflare.com';
const TURNSTILE = `${TURNSTILE_ORIGIN}/**`;

/** I njëjti ndërfaqe si Turnstile, por pa internet. Çdo widget jep një token tjetër. */
const fakeScript = `
  window.turnstile = {
    render(container, options) {
      container.textContent = 'Turnstile prove';
      setTimeout(() => {
        if (window.turnstileFails) options['error-callback']();
        else options.callback('prove-' + crypto.randomUUID());
      });
      return 'widget';
    },
    remove() {},
  };
`;

export const useFakeTurnstile = (context: BrowserContext) =>
  context.route(TURNSTILE, (route) =>
    route.fulfill({ contentType: 'text/javascript', body: fakeScript }),
  );

/** Si një bllokues reklamash. Kthen funksionin që e heq bllokimin. */
export async function blockTurnstile(page: Page) {
  await page.route(TURNSTILE, (route) => route.abort('blockedbyclient'));
  return () => page.unroute(TURNSTILE);
}

export const failTurnstile = (page: Page, fails: boolean) =>
  page.evaluate((value) => Object.assign(window, { turnstileFails: value }), fails);

/** Rrugët e Auth që CAPTCHA i mbron në cloud. Lokalisht Auth nuk e kontrollon token-in. */
const PROTECTED = /\/auth\/v1\/(signup|otp|recover|resend|magiclink|token\?grant_type=password)/;

/** Raporton çdo kërkesë të mbrojtur pa token, ose me një token të përdorur më parë. */
export function checkCaptchaTokens(page: Page, report: (problem: string) => void) {
  const used = new Set<unknown>();

  page.on('request', (request) => {
    const path = PROTECTED.exec(request.url())?.[1];
    if (!path || request.method() !== 'POST') {
      return;
    }
    const token: unknown = request.postDataJSON().gotrue_meta_security?.captcha_token;
    if (!token || used.has(token)) {
      report(`${path}: ${token ? 'token i përdorur më parë' : 'pa token CAPTCHA'}`);
    }
    used.add(token);
  });
}
