import { Navigate, type RouteObject } from 'react-router';
import { Layout } from './layout.tsx';
import type { SessionStage } from './lib/session.ts';
import { AddRelativePage } from './pages/add-relative.tsx';
import { BecomeViewerPage } from './pages/become-viewer.tsx';
import { CompleteProfilePage } from './pages/complete-profile.tsx';
import { ConfirmPage } from './pages/confirm.tsx';
import { DeleteLinkPage } from './pages/delete-link.tsx';
import { DeleteUnionPage } from './pages/delete-union.tsx';
import { EditPersonPage } from './pages/edit-person.tsx';
import { ForgotPasswordPage } from './pages/forgot-password.tsx';
import { LeaveTreePage } from './pages/leave-tree.tsx';
import { LinkPage } from './pages/link.tsx';
import { LoginPage } from './pages/login.tsx';
import { MembersPage } from './pages/members.tsx';
import { NewPersonPage } from './pages/new-person.tsx';
import { NewTreePage } from './pages/new-tree.tsx';
import { NotFoundPage } from './pages/not-found.tsx';
import { PersonPage } from './pages/person.tsx';
import { PersonsPage } from './pages/persons.tsx';
import { ProfilePage } from './pages/profile.tsx';
import { RegisterPage } from './pages/register.tsx';
import { RemoveMemberPage } from './pages/remove-member.tsx';
import { RenameTreePage } from './pages/rename-tree.tsx';
import { RestrictPersonPage } from './pages/restrict-person.tsx';
import { SetPasswordPage } from './pages/set-password.tsx';
import { TreePage } from './pages/tree.tsx';
import { UnionPage } from './pages/union.tsx';
import { TreesPage } from './pages/trees.tsx';

/** Gjendjet e hyrjes, dhe needsProfile: hyri me fjalëkalim, por nuk e ka plotësuar profilin. */
export type AppStage = SessionStage | 'needsProfile';

/**
 * Çdo gjendje ka listën e vet të faqeve. Një faqe që nuk është në listë nuk hapet dot,
 * prandaj një faqe e re mbrohet edhe kur dikush harron ta kontrollojë.
 */
const pages: Record<AppStage, RouteObject[]> = {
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
  needsProfile: [
    { path: '/complete-profile', element: <CompleteProfilePage /> },
    { path: '*', element: <Navigate to="/complete-profile" replace /> },
  ],
  signedIn: [
    { path: '/', element: <TreesPage /> },
    { path: '/trees/new', element: <NewTreePage /> },
    { path: '/trees/:id', element: <TreePage /> },
    { path: '/trees/:id/rename', element: <RenameTreePage /> },
    { path: '/trees/:id/persons', element: <PersonsPage /> },
    { path: '/trees/:id/persons/new', element: <NewPersonPage /> },
    { path: '/trees/:id/persons/:personId', element: <PersonPage /> },
    { path: '/trees/:id/persons/:personId/edit', element: <EditPersonPage /> },
    { path: '/trees/:id/persons/:personId/restrict', element: <RestrictPersonPage /> },
    { path: '/trees/:id/persons/:personId/add/:relation', element: <AddRelativePage /> },
    { path: '/trees/:id/persons/:personId/links/:relationId', element: <LinkPage /> },
    { path: '/trees/:id/persons/:personId/links/:relationId/delete', element: <DeleteLinkPage /> },
    { path: '/trees/:id/persons/:personId/unions/:relationId', element: <UnionPage /> },
    {
      path: '/trees/:id/persons/:personId/unions/:relationId/delete',
      element: <DeleteUnionPage />,
    },
    { path: '/trees/:id/members', element: <MembersPage /> },
    { path: '/trees/:id/members/:userId/remove', element: <RemoveMemberPage /> },
    { path: '/trees/:id/become-viewer', element: <BecomeViewerPage /> },
    { path: '/trees/:id/leave', element: <LeaveTreePage /> },
    { path: '/profile', element: <ProfilePage /> },
    // Një link emaili hapet edhe kur shfletuesi është i kyçur me një llogari tjetër
    { path: '/auth/confirm', element: <ConfirmPage /> },
    { path: '/login', element: <Navigate to="/" replace /> },
    { path: '/register', element: <Navigate to="/" replace /> },
    { path: '/forgot-password', element: <Navigate to="/" replace /> },
    { path: '/set-password', element: <Navigate to="/" replace /> },
    { path: '/complete-profile', element: <Navigate to="/" replace /> },
    { path: '*', element: <NotFoundPage /> },
  ],
};

export function routesFor(stage: AppStage): RouteObject[] {
  return [{ element: <Layout canLogOut={stage !== 'signedOut'} />, children: pages[stage] }];
}
