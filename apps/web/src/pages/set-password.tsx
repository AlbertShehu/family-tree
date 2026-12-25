import { useTranslation } from 'react-i18next';

export function SetPasswordPage() {
  const { t } = useTranslation();

  return (
    <>
      <h1 className="text-2xl font-semibold">{t('auth.setPassword.title')}</h1>
      <p className="mt-2 text-stone-600">{t('auth.setPassword.intro')}</p>
    </>
  );
}
