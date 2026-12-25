import { useTranslation } from 'react-i18next';

/** Shfaqet në vend të gjithë aplikacionit kur mungojnë variablat e Supabase. */
export function UnderConstructionPage() {
  const { t } = useTranslation();

  return (
    <main className="grid min-h-dvh place-content-center bg-stone-50 px-4 text-center text-stone-900">
      <h1 className="text-2xl font-semibold">{t('app.name')}</h1>
      <p className="mt-2 text-stone-600">{t('app.underConstruction')}</p>
    </main>
  );
}
