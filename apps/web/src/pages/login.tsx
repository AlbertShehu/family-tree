import { useTranslation } from 'react-i18next';

export function LoginPage() {
  const { t } = useTranslation();

  return (
    <>
      <h1 className="text-2xl font-semibold">{t('auth.login.title')}</h1>
      <p className="mt-2 text-stone-600">{t('auth.login.intro')}</p>
    </>
  );
}
