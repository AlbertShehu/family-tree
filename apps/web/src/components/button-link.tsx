import type { ReactNode } from 'react';
import { Link } from 'react-router';

/** Një link me pamjen e butonit kryesor. */
export function ButtonLink({ to, children }: { to: string; children: ReactNode }) {
  return (
    <Link
      to={to}
      className="mt-6 flex h-12 items-center justify-center rounded-lg bg-emerald-800 px-4 font-semibold text-white hover:bg-emerald-900"
    >
      {children}
    </Link>
  );
}
