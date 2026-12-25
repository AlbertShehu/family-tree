import { useTranslation } from 'react-i18next';
import { supabase } from './lib/supabase.ts';

function App() {
  const { t } = useTranslation();

  return (
    <main>
      <h1>{t('app.name')}</h1>
      <p>{supabase ? t('home.comingSoon') : t('app.underConstruction')}</p>
    </main>
  );
}

export default App;
