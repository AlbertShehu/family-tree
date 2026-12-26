import type { TranslationKey } from '@family-tree/shared';
import { useEffect, useState } from 'react';
import { Trans, useTranslation } from 'react-i18next';
import { RESEND_SECONDS } from '../lib/auth.ts';
import { useCaptcha } from './captcha.tsx';
import { FormError } from './form.tsx';
import { PageTitle } from './page-title.tsx';
import { TextLink } from './text-link.tsx';

export interface SentEmail {
  email: string;
  /** Koha e dërgimit, në milisekonda. */
  at: number;
}

const secondsLeft = (at: number) =>
  Math.min(RESEND_SECONDS, Math.max(0, Math.ceil(RESEND_SECONDS - (Date.now() - at) / 1000)));

function useCountdown(at: number) {
  const [seconds, setSeconds] = useState(() => secondsLeft(at));

  useEffect(() => {
    const timer = setInterval(() => setSeconds(secondsLeft(at)), 250);
    return () => clearInterval(timer);
  }, [at]);

  return seconds;
}

interface CheckEmailProps {
  sent: SentEmail;
  sentText: 'auth.checkEmail.sent' | 'auth.forgotPassword.sent';
  changeAddressTo: string;
  onResend: (captchaToken?: string) => Promise<TranslationKey | null>;
}

export function CheckEmail({ sent, sentText, changeAddressTo, onResend }: CheckEmailProps) {
  const { t } = useTranslation();
  const { captcha, withCaptcha } = useCaptcha();
  const seconds = useCountdown(sent.at);
  const [error, setError] = useState<TranslationKey | null>(null);
  const [pending, setPending] = useState(false);

  async function resend() {
    setPending(true);
    try {
      setError(await withCaptcha(onResend));
    } catch {
      setError('errors.unknown');
    } finally {
      setPending(false);
    }
  }

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.checkEmail.title')}>
        <Trans
          i18nKey={sentText}
          values={{ email: sent.email }}
          components={{ strong: <strong className="break-words text-stone-900" /> }}
        />
      </PageTitle>
      <p className="mt-4 text-stone-600">{t('auth.checkEmail.notArrived')}</p>
      <div className="mt-5 space-y-5">
        <FormError error={error} />
        {captcha}
        <button
          type="button"
          disabled={pending || seconds > 0}
          onClick={() => void resend()}
          className="h-12 w-full rounded-lg border border-stone-400 bg-white font-semibold disabled:text-stone-500"
        >
          {seconds > 0 ? t('auth.checkEmail.resendIn', { seconds }) : t('auth.checkEmail.resend')}
        </button>
      </div>
      <p className="mt-1.5 text-sm text-stone-600">{t('auth.checkEmail.onlyLast')}</p>
      <TextLink text={t('auth.checkEmail.wrongAddress')} to={changeAddressTo}>
        {t('auth.checkEmail.changeAddress')}
      </TextLink>
      <TextLink text={t('auth.checkEmail.otherDevice')} to="/login">
        {t('auth.register.logIn')}
      </TextLink>
    </div>
  );
}
