import { useTranslation } from 'react-i18next';
import { Link, Outlet } from 'react-router';

/** Korniza e përbashkët: koka lart dhe faqja aktuale poshtë saj. */
export function Layout() {
  const { t } = useTranslation();

  return (
    <div className="min-h-dvh bg-stone-50 text-stone-900">
      <header className="border-b border-stone-200 bg-white">
        <div className="mx-auto max-w-3xl px-4 py-3">
          <Link to="/" className="text-lg font-semibold">
            {t('app.name')}
          </Link>
        </div>
      </header>
      <main className="mx-auto max-w-3xl px-4 py-8">
        <Outlet />
      </main>
    </div>
  );
}
