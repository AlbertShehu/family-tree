import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { Link, useLocation, useNavigate } from 'react-router';
import { NewPasswordForm } from '../components/new-password-form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { TextLink } from '../components/text-link.tsx';
import { openEmailLink, savePassword } from '../lib/auth.ts';
import { type EmailLink, readEmailLink } from '../lib/email-link.ts';
import { useHoldPages } from '../lib/session.ts';

function InvalidLink({ type = 'signup' }: { type?: EmailLink['type'] | undefined }) {
  const { t } = useTranslation();

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.invalidLink.title')}>{t('auth.invalidLink.text')}</PageTitle>
      <Link
        to={type === 'recovery' ? '/forgot-password' : '/register'}
        className="mt-6 flex h-12 items-center justify-center rounded-lg bg-emerald-800 font-semibold text-white hover:bg-emerald-900"
      >
        {t('auth.invalidLink.requestNew')}
      </Link>
      <TextLink
        text={
          type === 'recovery'
            ? t('auth.resetPassword.alreadyDone')
            : t('auth.invalidLink.alreadyDone')
        }
        to="/login"
      >
        {t('auth.register.logIn')}
      </TextLink>
    </div>
  );
}

/** Heq token-in e përdorur nga adresa dhe nga hyrja aktuale e historikut. */
function clearLinkFromAddress() {
  window.history.replaceState(window.history.state, '', window.location.pathname);
}

/**
 * Hapja e linkut nuk e përdor token-in, sepse disa shërbime emaili i hapin vetë linqet për
 * t'i kontrolluar. Token-i përdoret vetëm kur përdoruesi ruan fjalëkalimin.
 */
export function ConfirmPage() {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const holdPages = useHoldPages();
  const link = readEmailLink(useLocation().hash);
  const [rejectedLink, setRejectedLink] = useState<EmailLink>();

  if (!link || link.tokenHash === rejectedLink?.tokenHash) {
    return <InvalidLink type={rejectedLink?.type} />;
  }

  async function finish(openedLink: EmailLink, password: string) {
    const linkError = await openEmailLink(openedLink);
    if (linkError === 'invalidLink') {
      clearLinkFromAddress();
      setRejectedLink(openedLink);
      return null;
    }
    if (linkError) {
      return linkError;
    }

    clearLinkFromAddress();
    // Nëse kjo dështon, sesioni mbetet "otp" dhe hapet "Vendos fjalëkalimin"
    const passwordError = await savePassword(password);
    if (!passwordError) {
      void navigate('/', { replace: true });
    }
    return passwordError;
  }

  const texts = link.type === 'recovery' ? 'auth.resetPassword' : 'auth.confirm';

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t(`${texts}.title`)}>{t(`${texts}.intro`)}</PageTitle>
      <NewPasswordForm
        submitLabel={t(`${texts}.submit`)}
        onSave={(password) => holdPages(() => finish(link, password))}
      />
    </div>
  );
}
