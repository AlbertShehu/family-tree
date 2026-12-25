import { Navigate, type RouteObject } from 'react-router';
import { Layout } from './layout.tsx';
import type { SessionStage } from './lib/session.ts';
import { HomePage } from './pages/home.tsx';
import { LoginPage } from './pages/login.tsx';
import { NotFoundPage } from './pages/not-found.tsx';
import { SetPasswordPage } from './pages/set-password.tsx';

/**
 * Çdo gjendje ka listën e vet të faqeve. Një faqe që nuk është në listë nuk hapet dot,
 * prandaj një faqe e re mbrohet edhe kur dikush harron ta kontrollojë.
 */
const pages: Record<SessionStage, RouteObject[]> = {
  signedOut: [
    { path: '/login', element: <LoginPage /> },
    { path: '*', element: <Navigate to="/login" replace /> },
  ],
  needsPassword: [
    { path: '/set-password', element: <SetPasswordPage /> },
    { path: '*', element: <Navigate to="/set-password" replace /> },
  ],
  signedIn: [
    { path: '/', element: <HomePage /> },
    { path: '/login', element: <Navigate to="/" replace /> },
    { path: '/set-password', element: <Navigate to="/" replace /> },
    { path: '*', element: <NotFoundPage /> },
  ],
};

export function routesFor(stage: SessionStage): RouteObject[] {
  return [{ element: <Layout />, children: pages[stage] }];
}
