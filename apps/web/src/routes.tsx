import { Navigate, type RouteObject } from 'react-router';
import { Layout } from './layout.tsx';
import type { SessionStage } from './lib/session.ts';
import { ConfirmPage } from './pages/confirm.tsx';
import { ForgotPasswordPage } from './pages/forgot-password.tsx';
import { HomePage } from './pages/home.tsx';
import { LoginPage } from './pages/login.tsx';
import { NotFoundPage } from './pages/not-found.tsx';
import { RegisterPage } from './pages/register.tsx';
import { SetPasswordPage } from './pages/set-password.tsx';

/**
 * Çdo gjendje ka listën e vet të faqeve. Një faqe që nuk është në listë nuk hapet dot,
 * prandaj një faqe e re mbrohet edhe kur dikush harron ta kontrollojë.
 */
const pages: Record<SessionStage, RouteObject[]> = {
  signedOut: [
    { path: '/login', element: <LoginPage /> },
    { path: '/register', element: <RegisterPage /> },
    { path: '/forgot-password', element: <ForgotPasswordPage /> },
    { path: '/auth/confirm', element: <ConfirmPage /> },
    { path: '*', element: <Navigate to="/login" replace /> },
  ],
  needsPassword: [
    { path: '/set-password', element: <SetPasswordPage /> },
    { path: '*', element: <Navigate to="/set-password" replace /> },
  ],
  signedIn: [
    { path: '/', element: <HomePage /> },
    // Një link emaili hapet edhe kur shfletuesi është i kyçur me një llogari tjetër
    { path: '/auth/confirm', element: <ConfirmPage /> },
    { path: '/login', element: <Navigate to="/" replace /> },
    { path: '/register', element: <Navigate to="/" replace /> },
    { path: '/forgot-password', element: <Navigate to="/" replace /> },
    { path: '/set-password', element: <Navigate to="/" replace /> },
    { path: '*', element: <NotFoundPage /> },
  ],
};

export function routesFor(stage: SessionStage): RouteObject[] {
  return [{ element: <Layout canLogOut={stage !== 'signedOut'} />, children: pages[stage] }];
}
