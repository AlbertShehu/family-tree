import type { ComponentProps } from 'react';
import { useTranslation } from 'react-i18next';
import { logOut } from '../lib/auth.ts';

export function LogOutButton(props: ComponentProps<'button'>) {
  const { t } = useTranslation();

  return (
    <button type="button" onClick={() => void logOut()} {...props}>
      {t('auth.logOut')}
    </button>
  );
}
