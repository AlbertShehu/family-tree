import { useTranslation } from 'react-i18next';
import { NewPasswordForm } from '../components/new-password-form.tsx';
import { PageTitle } from '../components/page-title.tsx';
import { savePassword } from '../lib/auth.ts';

/** Kur linku i emailit u pranua, por fjalëkalimi nuk u ruajt, p.sh. sepse ra lidhja. */
export function SetPasswordPage() {
  const { t } = useTranslation();

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.setPassword.title')}>{t('auth.setPassword.intro')}</PageTitle>
      <NewPasswordForm submitLabel={t('auth.setPassword.submit')} onSave={savePassword} />
    </div>
  );
}
