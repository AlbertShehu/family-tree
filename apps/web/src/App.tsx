import type { SupabaseClient } from '@supabase/supabase-js';
import { useTranslation } from 'react-i18next';
import { BrowserRouter, useRoutes } from 'react-router';
import { AccountContext, ReloadProfileContext, useProfileState } from './lib/profile.ts';
import { HoldPagesContext, useSessionState } from './lib/session.ts';
import { supabase } from './lib/supabase.ts';
import { ProfileUnavailablePage } from './pages/profile-unavailable.tsx';
import { UnderConstructionPage } from './pages/under-construction.tsx';
import { type AppStage, routesFor } from './routes.tsx';

function Loading() {
  const { t } = useTranslation();
  return <p className="p-4 text-stone-600">{t('app.loading')}</p>;
}

function Pages({ stage }: { stage: AppStage }) {
  return useRoutes(routesFor(stage));
}

/** Lexon profilin dhe vendos nëse hapet aplikacioni apo "Plotëso profilin". */
function SignedInPages({ userId, email }: { userId: string; email: string }) {
  const { state, reload, setProfile } = useProfileState();

  if (state.status === 'loading') {
    return <Loading />;
  }
  // Kur profili nuk lexohet dot, nuk dimë nëse mungon. Prandaj nuk kërkojmë plotësimin e tij.
  if (state.status === 'failed') {
    return <ProfileUnavailablePage error={state.error} onRetry={reload} />;
  }

  const { profile } = state;
  if (!profile) {
    return (
      <ReloadProfileContext value={reload}>
        <Pages stage="needsProfile" />
      </ReloadProfileContext>
    );
  }

  return (
    <AccountContext value={{ userId, email, profile, setProfile }}>
      <Pages stage="signedIn" />
    </AccountContext>
  );
}

function ConnectedApp({ client }: { client: Pick<SupabaseClient, 'auth'> }) {
  const { state, holdPages } = useSessionState(client);

  // Pa këtë, një përdorues i kyçur do të shihte për një çast faqen e hyrjes
  if (!state) {
    return <Loading />;
  }

  return (
    <HoldPagesContext value={holdPages}>
      <BrowserRouter>
        {state.stage === 'signedIn' ? (
          // Me key, një llogari tjetër nuk sheh kurrë profilin e llogarisë së mëparshme
          <SignedInPages key={state.userId} userId={state.userId ?? ''} email={state.email ?? ''} />
        ) : (
          <Pages stage={state.stage} />
        )}
      </BrowserRouter>
    </HoldPagesContext>
  );
}

function App() {
  return supabase ? <ConnectedApp client={supabase} /> : <UnderConstructionPage />;
}

export default App;
