import { useTranslation } from 'react-i18next';
import { Link } from 'react-router';

export function NotFoundPage() {
  const { t } = useTranslation();

  return (
    <>
      <h1 className="text-2xl font-semibold">{t('notFound.title')}</h1>
      <p className="mt-2 text-stone-600">{t('notFound.text')}</p>
      <Link to="/" className="mt-4 inline-block text-emerald-800 underline">
        {t('notFound.backHome')}
      </Link>
    </>
  );
}
