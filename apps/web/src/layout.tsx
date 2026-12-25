import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { Link, Outlet } from 'react-router';
import { LogOutButton } from './components/log-out-button.tsx';

/** Korniza e përbashkët: koka lart dhe faqja aktuale poshtë saj. */
export function Layout({ canLogOut, children }: { canLogOut: boolean; children?: ReactNode }) {
  const { t } = useTranslation();

  return (
    <div className="min-h-dvh bg-stone-50 text-stone-900">
      <header className="border-b border-stone-200 bg-white">
        <div className="mx-auto flex max-w-3xl items-center justify-between px-4">
          <Link to="/" className="py-3 text-lg font-semibold">
            {t('app.name')}
          </Link>
          {canLogOut && (
            <LogOutButton className="-mr-3 h-11 px-3 font-medium text-emerald-800 underline" />
          )}
        </div>
      </header>
      <main className="mx-auto max-w-3xl px-4 py-8">{children ?? <Outlet />}</main>
    </div>
  );
}
