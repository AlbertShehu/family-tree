import type { ReactNode } from 'react';
import { useTranslation } from 'react-i18next';
import { Link, Outlet } from 'react-router';
import { LogOutButton } from './components/log-out-button.tsx';
import { useAccount } from './lib/profile.ts';

/** Korniza e përbashkët: koka lart dhe faqja aktuale poshtë saj. */
export function Layout({ canLogOut, children }: { canLogOut: boolean; children?: ReactNode }) {
  const { t } = useTranslation();
  const account = useAccount();

  return (
    <div className="min-h-dvh bg-stone-50 text-stone-900">
      <header className="border-b border-stone-200 bg-white">
        <div className="mx-auto flex max-w-3xl items-center justify-between gap-6 px-4">
          <Link to="/" className="shrink-0 py-3 text-lg font-semibold">
            {t('app.name')}
          </Link>
          {canLogOut && (
            <nav className="flex min-w-0 items-center gap-2 font-medium text-emerald-800">
              {account && (
                <Link to="/profile" className="truncate py-3 underline">
                  {account.profile.displayName}
                </Link>
              )}
              <LogOutButton className="-mr-3 h-11 shrink-0 px-3 underline" />
            </nav>
          )}
        </div>
      </header>
      <main className="mx-auto max-w-3xl px-4 py-8">{children ?? <Outlet />}</main>
    </div>
  );
}
