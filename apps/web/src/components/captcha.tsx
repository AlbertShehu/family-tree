import type { TranslationKey } from '@family-tree/shared';
import { useEffect, useRef } from 'react';
import { prepareCaptcha, solveCaptcha } from '../lib/turnstile.ts';

type Action = (captchaToken: string | undefined) => Promise<TranslationKey | null>;

/**
 * Për kërkesat që Supabase Auth i pranon vetëm me CAPTCHA: hyrjen, regjistrimin dhe
 * fjalëkalimin e ri. Veprimi nuk niset pa kaluar kontrolli.
 */
export function useCaptcha() {
  const container = useRef<HTMLDivElement>(null);
  useEffect(prepareCaptcha, []);

  return {
    /** Vendi ku del widget-i. Është bosh derisa të dërgohet formulari. */
    captcha: <div ref={container} className="empty:hidden" />,
    withCaptcha: async (action: Action): Promise<TranslationKey | null> => {
      const { token, error } = await solveCaptcha(container.current!);
      return error ?? action(token);
    },
  };
}
