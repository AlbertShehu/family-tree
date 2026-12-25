import type { ReactNode } from 'react';
import { Link } from 'react-router';

/** Linku mbi titull që të kthen te faqja më lart. */
export function BackLink({ to, children }: { to: string; children: ReactNode }) {
  return (
    <p className="mb-3">
      <Link to={to} className="text-emerald-800 underline">
        {children}
      </Link>
    </p>
  );
}
