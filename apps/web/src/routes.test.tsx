import sq from '@family-tree/shared/locales/sq.json';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter, matchRoutes, useRoutes } from 'react-router';
import { describe, expect, test } from 'vitest';
import './i18n.ts';
import type { SessionStage } from './lib/session.ts';
import { routesFor } from './routes.tsx';

function Pages({ stage }: { stage: SessionStage }) {
  return useRoutes(routesFor(stage));
}

const render = (stage: SessionStage, path: string) =>
  renderToStaticMarkup(
    <MemoryRouter initialEntries={[path]}>
      <Pages stage={stage} />
    </MemoryRouter>,
  );

/** Titulli i faqes që shfaqet, ose adresa ku çon ridrejtimi. */
function open(stage: SessionStage, path: string) {
  const html = render(stage, path);
  const title = /<h1[^>]*>([^<]*)<\/h1>/.exec(html)?.[1];
  if (title) {
    return title;
  }

  const element = matchRoutes(routesFor(stage), path)?.at(-1)?.route.element;
  return `→ ${(element as { props: { to: string } }).props.to}`;
}

const stages: SessionStage[] = ['signedOut', 'needsPassword', 'signedIn'];

/** Çdo adresë e aplikacionit. Një faqe e re hyn vetë në këto teste. */
const allPaths = [
  ...new Set(stages.flatMap((stage) => routesFor(stage)[0]!.children!.map(({ path }) => path!))),
].filter((path) => path !== '*');

describe('sesioni nga një link emaili (otp)', () => {
  test('adresat e aplikacionit gjenden', () => {
    expect(allPaths).toEqual(
      expect.arrayContaining(['/', '/login', '/register', '/auth/confirm', '/set-password']),
    );
  });

  test('"Vendos fjalëkalimin" hapet', () => {
    expect(open('needsPassword', '/set-password')).toBe(sq.auth.setPassword.title);
  });

  test.each([
    ...allPaths.filter((path) => path !== '/set-password'),
    '/auth/confirm#token_hash=abc123&type=signup',
    '/trees/1/members',
    '/nuk-ekziston',
  ])('%s nuk hapet dhe çon te "Vendos fjalëkalimin"', (path) => {
    expect(open('needsPassword', path)).toBe('→ /set-password');
  });
});

test.each<[SessionStage, string, string]>([
  ['signedOut', '/login', sq.auth.login.title],
  ['signedOut', '/register', sq.auth.register.title],
  ['signedOut', '/forgot-password', sq.auth.forgotPassword.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=signup', sq.auth.confirm.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=recovery', sq.auth.resetPassword.title],
  ['signedOut', '/auth/confirm#token_hash=abc123&type=email', sq.auth.invalidLink.title],
  ['signedOut', '/auth/confirm', sq.auth.invalidLink.title],
  ['signedOut', '/', '→ /login'],
  ['signedOut', '/set-password', '→ /login'],
  ['signedOut', '/trees/1', '→ /login'],
  ['signedIn', '/', sq.home.title],
  ['signedIn', '/login', '→ /'],
  ['signedIn', '/register', '→ /'],
  ['signedIn', '/forgot-password', '→ /'],
  ['signedIn', '/set-password', '→ /'],
  ['signedIn', '/nuk-ekziston', sq.notFound.title],
])('%s te %s: %s', (stage, path, expected) => {
  expect(open(stage, path)).toBe(expected);
});

test.each<[SessionStage, string, boolean]>([
  ['signedOut', '/login', false],
  ['needsPassword', '/set-password', true],
  ['signedIn', '/', true],
])('butoni "Dil" për %s te %s: %s', (stage, path, visible) => {
  expect(render(stage, path).includes(`>${sq.auth.logOut}</button>`)).toBe(visible);
});
