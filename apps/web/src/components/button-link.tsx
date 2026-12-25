import type { ReactNode } from 'react';
import { Link } from 'react-router';

const styles = {
  primary: 'bg-emerald-800 text-white hover:bg-emerald-900',
  secondary: 'border border-stone-400 bg-white hover:bg-stone-100',
};

interface ButtonLinkProps {
  to: string;
  variant?: keyof typeof styles;
  children: ReactNode;
}

/** Një link me pamjen e një butoni. */
export function ButtonLink({ to, variant = 'primary', children }: ButtonLinkProps) {
  return (
    <Link
      to={to}
      className={`mt-6 flex h-12 items-center justify-center rounded-lg px-4 font-semibold ${styles[variant]}`}
    >
      {children}
    </Link>
  );
}
