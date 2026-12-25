import { useTranslation } from 'react-i18next';
import { PageTitle } from '../components/page-title.tsx';
import { TextLink } from '../components/text-link.tsx';

export function LoginPage() {
  const { t } = useTranslation();

  return (
    <div className="mx-auto max-w-sm">
      <PageTitle title={t('auth.login.title')}>{t('auth.login.intro')}</PageTitle>
      <TextLink text={t('auth.login.noAccount')} to="/register">
        {t('auth.login.createOne')}
      </TextLink>
    </div>
  );
}
