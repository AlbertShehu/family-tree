import type { ReactNode } from 'react';
import { Link } from 'react-router';

/** Një pyetje e shkurtër dhe linku pas saj, p.sh. "Ke llogari? Hyr". */
export function TextLink({
  text,
  to,
  children,
}: {
  text: string;
  to: string;
  children: ReactNode;
}) {
  return (
    <p className="mt-5">
      {text}{' '}
      <Link to={to} className="text-emerald-800 underline">
        {children}
      </Link>
    </p>
  );
}
