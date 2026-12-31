import sq from '@family-tree/shared/locales/sq.json';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter, matchRoutes, useRoutes } from 'react-router';
import { describe, expect, test } from 'vitest';
import './i18n.ts';
import { type Account, AccountContext } from './lib/profile.ts';
import { type AppStage, routesFor } from './routes.tsx';

function Pages({ stage }: { stage: AppStage }) {
  return useRoutes(routesFor(stage));
}

const agim: Account = {
  userId: 'agim',
  email: 'agim@example.test',
  profile: { displayName: 'Agim' },
  setProfile: () => {},
};

const render = (stage: AppStage, path: string) =>
  renderToStaticMarkup(
    <AccountContext value={stage === 'signedIn' ? agim : null}>
      <MemoryRouter initialEntries={[path]}>
        <Pages stage={stage} />
      </MemoryRouter>
    </AccountContext>,
  );

/** Titulli i faqes që shfaqet, ose adresa ku çon ridrejtimi. */
function open(stage: AppStage, path: string) {
  const html = render(stage, path);
  const title = /<h1[^>]*>([^<]*)<\/h1>/.exec(html)?.[1];
  if (title) {
    return title;
  }

  const element = matchRoutes(routesFor(stage), path)?.at(-1)?.route.element;
  return `→ ${(element as { props: { to: string } }).props.to}`;
}

const stages: AppStage[] = ['signedOut', 'needsPassword', 'needsProfile', 'signedIn'];

/** Çdo adresë e aplikacionit. Një faqe e re hyn vetë në këto teste. */
const allPaths = [
  ...new Set(stages.flatMap((stage) => routesFor(stage)[0]!.children!.map(({ path }) => path!))),
].filter((path) => path !== '*');

test('adresat e aplikacionit gjenden', () => {
  expect(allPaths).toEqual(
    expect.arrayContaining(['/', '/login', '/register', '/auth/confirm', '/set-password']),
  );
});

describe.each<[string, AppStage, string, string]>([
  [
    'sesioni nga një link emaili (otp)',
    'needsPassword',
    '/set-password',
    sq.auth.setPassword.title,
  ],
  ['pa profil', 'needsProfile', '/complete-profile', sq.profile.complete.title],
])('%s', (_, stage, onlyPath, title) => {
  test(`hapet "${title}"`, () => {
    expect(open(stage, onlyPath)).toBe(title);
  });

  test.each([
    ...allPaths.filter((path) => path !== onlyPath),
    '/auth/confirm#token_hash=abc123&type=signup',
    '/trees/1/members',
    '/nuk-ekziston',
  ])(`%s nuk hapet dhe çon te ${onlyPath}`, (path) => {
    expect(open(stage, path)).toBe(`→ ${onlyPath}`);
  });
});

test.each<[AppStage, string, string]>([
  ['signedOut', '/login', sq.auth.login.title],
  ['signedOut', '/register', sq.auth.register.title],
  ['signedOut', '/forgot-password', sq.auth.forgotPassword.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=signup', sq.auth.confirm.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=recovery', sq.auth.resetPassword.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=email', sq.auth.invalidLink.title],
  ['signedOut', '/auth/confirm', sq.auth.invalidLink.title],
  ['signedOut', '/', '→ /login'],
  ['signedOut', '/set-password', '→ /login'],
  ['signedOut', '/complete-profile', '→ /login'],
  ['signedOut', '/profile', '→ /login'],
  ['signedOut', '/trees/1', '→ /login'],
  ['signedOut', '/trees/1/rename', '→ /login'],
  ['signedOut', '/trees/1/persons', '→ /login'],
  ['signedOut', '/trees/1/persons/new', '→ /login'],
  ['signedOut', '/trees/1/persons/2', '→ /login'],
  ['signedOut', '/trees/1/persons/2/edit', '→ /login'],
  ['signedOut', '/trees/1/persons/2/restrict', '→ /login'],
  ['signedOut', '/trees/1/persons/2/add/parent', '→ /login'],
  ['signedOut', '/trees/1/persons/2/links/3', '→ /login'],
  ['signedOut', '/trees/1/persons/2/links/3/delete', '→ /login'],
  ['signedOut', '/trees/1/persons/2/unions/3', '→ /login'],
  ['signedOut', '/trees/1/persons/2/unions/3/delete', '→ /login'],
  ['signedOut', '/trees/1/members/2/remove', '→ /login'],
  ['signedOut', '/trees/1/become-viewer', '→ /login'],
  ['signedOut', '/trees/1/leave', '→ /login'],
  ['signedIn', '/', sq.trees.title],
  ['signedIn', '/trees/new', sq.trees.new.title],
  ['signedIn', '/profile', sq.profile.mine.title],
  ['signedIn', '/login', '→ /'],
  ['signedIn', '/register', '→ /'],
  ['signedIn', '/forgot-password', '→ /'],
  ['signedIn', '/set-password', '→ /'],
  ['signedIn', '/complete-profile', '→ /'],
  ['signedIn', '/nuk-ekziston', sq.notFound.title],
])('%s te %s: %s', (stage, path, expected) => {
  expect(open(stage, path)).toBe(expected);
});

test.each([
  '/trees/1',
  '/trees/1/rename',
  '/trees/1/persons',
  '/trees/1/persons/new',
  '/trees/1/persons/2',
  '/trees/1/persons/2/edit',
  '/trees/1/persons/2/restrict',
  '/trees/1/persons/2/add/parent',
  '/trees/1/persons/2/links/3',
  '/trees/1/persons/2/links/3/delete',
  '/trees/1/persons/2/unions/3',
  '/trees/1/persons/2/unions/3/delete',
  '/trees/1/members',
  '/trees/1/members/2/remove',
  '/trees/1/become-viewer',
  '/trees/1/leave',
])('%s lexon trungun para se të tregojë diçka', (path) => {
  const html = render('signedIn', path);

  expect(html).toContain(sq.app.loading);
  expect(html).not.toMatch(/<h1|<form/);
});

test.each<[AppStage, string, boolean]>([
  ['signedOut', '/login', false],
  ['needsPassword', '/set-password', true],
  ['needsProfile', '/complete-profile', true],
  ['signedIn', '/', true],
])('butoni "Dil" për %s te %s: %s', (stage, path, visible) => {
  expect(render(stage, path).includes(`>${sq.auth.logOut}</button>`)).toBe(visible);
});

test('emri lart djathtas çon te profili, vetëm kur aplikacioni është i hapur', () => {
  const link = /<a [^>]*href="\/profile"[^>]*>Agim<\/a>/;

  expect(render('signedIn', '/')).toMatch(link);
  expect(render('needsProfile', '/complete-profile')).not.toContain('/profile"');
  expect(render('needsPassword', '/set-password')).not.toContain('/profile"');
});

test('"Profili im" tregon emailin vetëm për lexim dhe emrin aktual te fusha', () => {
  const html = render('signedIn', '/profile');

  expect(html).toContain('agim@example.test');
  expect(html).not.toMatch(/<input[^>]*agim@example.test/);
  expect(html).toMatch(/<input[^>]*value="Agim"/);
});
