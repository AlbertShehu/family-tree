import { BrowserRouter, Route, Routes } from 'react-router';
import { Layout } from './layout.tsx';
import { supabase } from './lib/supabase.ts';
import { HomePage } from './pages/home.tsx';
import { NotFoundPage } from './pages/not-found.tsx';
import { UnderConstructionPage } from './pages/under-construction.tsx';

function App() {
  if (!supabase) {
    return <UnderConstructionPage />;
  }

  return (
    <BrowserRouter>
      <Routes>
        <Route element={<Layout />}>
          <Route index element={<HomePage />} />
          <Route path="*" element={<NotFoundPage />} />
        </Route>
      </Routes>
    </BrowserRouter>
  );
}

export default App;
