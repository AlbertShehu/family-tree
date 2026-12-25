import type { SupabaseClient } from '@supabase/supabase-js';
import { useTranslation } from 'react-i18next';
import { BrowserRouter, useRoutes } from 'react-router';
import { HoldPagesContext, type SessionStage, useSessionStage } from './lib/session.ts';
import { supabase } from './lib/supabase.ts';
import { UnderConstructionPage } from './pages/under-construction.tsx';
import { routesFor } from './routes.tsx';

function Pages({ stage }: { stage: SessionStage }) {
  return useRoutes(routesFor(stage));
}

function ConnectedApp({ client }: { client: Pick<SupabaseClient, 'auth'> }) {
  const { t } = useTranslation();
  const { stage, holdPages } = useSessionStage(client);

  // Pa këtë, një përdorues i kyçur do të shihte për një çast faqen e hyrjes
  if (!stage) {
    return <p className="p-4 text-stone-600">{t('app.loading')}</p>;
  }

  return (
    <HoldPagesContext value={holdPages}>
      <BrowserRouter>
        <Pages stage={stage} />
      </BrowserRouter>
    </HoldPagesContext>
  );
}

function App() {
  return supabase ? <ConnectedApp client={supabase} /> : <UnderConstructionPage />;
}

export default App;
