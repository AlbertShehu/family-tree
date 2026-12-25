import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { Link, useLocation, useNavigate } from 'react-router';
import { NewPasswordForm } from '../components/new-password-form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { TextLink } from '../components/text-link.tsx';
import { openSignUpLink, savePassword } from '../lib/auth.ts';
import { readEmailLink } from '../lib/email-link.ts';
import { useHoldPages } from '../lib/session.ts';

function InvalidLink() {
  const { t } = useTranslation();

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.invalidLink.title')}>{t('auth.invalidLink.text')}</PageTitle>
      <Link
        to="/register"
        className="mt-6 flex h-12 items-center justify-center rounded-lg bg-emerald-800 font-semibold text-white hover:bg-emerald-900"
      >
        {t('auth.invalidLink.requestNew')}
      </Link>
      <TextLink text={t('auth.invalidLink.alreadyDone')} to="/login">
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
  const [rejectedToken, setRejectedToken] = useState<string>();

  if (link?.type !== 'signup' || link.tokenHash === rejectedToken) {
    return <InvalidLink />;
  }

  async function finish(tokenHash: string, password: string) {
    const linkError = await openSignUpLink(tokenHash);
    if (linkError === 'invalidLink') {
      clearLinkFromAddress();
      setRejectedToken(tokenHash);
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

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.confirm.title')}>{t('auth.confirm.intro')}</PageTitle>
      <NewPasswordForm
        submitLabel={t('auth.confirm.submit')}
        onSave={(password) => holdPages(() => finish(link.tokenHash, password))}
      />
    </div>
  );
}
