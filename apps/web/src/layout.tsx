import { useTranslation } from 'react-i18next';
import { Link, Outlet } from 'react-router';
import { logOut } from './lib/auth.ts';

/** Korniza e përbashkët: koka lart dhe faqja aktuale poshtë saj. */
export function Layout({ canLogOut }: { canLogOut: boolean }) {
  const { t } = useTranslation();

  return (
    <div className="min-h-dvh bg-stone-50 text-stone-900">
      <header className="border-b border-stone-200 bg-white">
        <div className="mx-auto flex max-w-3xl items-center justify-between px-4">
          <Link to="/" className="py-3 text-lg font-semibold">
            {t('app.name')}
          </Link>
          {canLogOut && (
            <button
              type="button"
              onClick={() => void logOut()}
              className="-mr-3 h-11 px-3 font-medium text-emerald-800 underline"
            >
              {t('auth.logOut')}
            </button>
          )}
        </div>
      </header>
      <main className="mx-auto max-w-3xl px-4 py-8">
        <Outlet />
      </main>
    </div>
  );
}
