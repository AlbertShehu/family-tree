import sq from '@family-tree/shared/locales/sq.json';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { beforeEach, describe, expect, test, vi } from 'vitest';
import './i18n.ts';
import {
  becomeViewer,
  leaveTree,
  type Member,
  readTreeMembers,
  revokeViewer,
} from './lib/members.ts';
import { type Account, AccountContext } from './lib/profile.ts';
import type { Tree } from './lib/trees.ts';
import { BecomeViewer } from './pages/become-viewer.tsx';
import { LeaveTree } from './pages/leave-tree.tsx';
import { MemberList } from './pages/members.tsx';
import { RemoveMember } from './pages/remove-member.tsx';

const rpc = vi.hoisted(() => vi.fn());
vi.mock('./lib/supabase.ts', () => ({ supabase: null, connectedSupabase: () => ({ rpc }) }));
beforeEach(() => rpc.mockReset());

const joinedAt = new Date('2026-12-24T12:00:00Z');
const agim: Member = { userId: 'agim', name: 'Agim', role: 'OWNER', joinedAt };
const besa: Member = { userId: 'besa', name: 'Besa', role: 'OWNER', joinedAt };
const cena: Member = { userId: 'cena', name: 'Cena', role: 'VIEWER', joinedAt };
const members = [agim, besa, cena];

const owned: Tree = { id: '1', name: 'Familja', role: 'OWNER', deletionDueAt: null };
const viewed: Tree = { ...owned, role: 'VIEWER' };
const pendingDeletion: Tree = { ...owned, deletionDueAt: new Date('2027-01-24T12:00:00Z') };

const accountOf = ({ userId, name }: Member): Account => ({
  userId,
  email: `${userId}@example.test`,
  profile: { displayName: name },
  setProfile: () => {},
});

const render = (page: ReactNode, me = agim) =>
  renderToStaticMarkup(
    <AccountContext value={accountOf(me)}>
      <MemoryRouter>{page}</MemoryRouter>
    </AccountContext>,
  );

const removeLinks = (html: string) =>
  [...html.matchAll(/href="\/trees\/1\/members\/([^/]+)\/remove"/g)].map(([, id]) => id);

describe('lista', () => {
  test('tregon emrin, rolin dhe datën, dhe cili jam unë', () => {
    const html = render(<MemberList tree={owned} members={members} />);
    const texts = [...html.matchAll(/<p class="(?:font-semibold|text-sm)[^>]*>([^<]*)</g)];

    expect(texts.map(([, text]) => text)).toEqual([
      'Agim (ti)',
      'Pronar · që nga 24 dhjetor 2026',
      'Besa',
      'Pronar · që nga 24 dhjetor 2026',
      'Cena',
      'Shikues · që nga 24 dhjetor 2026',
    ]);
  });

  test('pronari heq vetëm shikuesit, edhe në pritje të fshirjes', () => {
    expect(removeLinks(render(<MemberList tree={owned} members={members} />))).toEqual(['cena']);
    expect(removeLinks(render(<MemberList tree={pendingDeletion} members={members} />))).toEqual([
      'cena',
    ]);
  });

  test('shikuesi nuk heq askënd', () => {
    expect(removeLinks(render(<MemberList tree={viewed} members={members} />, cena))).toEqual([]);
  });

  test.each([
    ['pronari', owned, ['become-viewer', 'leave']],
    ['shikuesi', viewed, ['leave']],
    ['pronari në pritje të fshirjes', pendingDeletion, []],
    ['shikuesi në pritje të fshirjes', { ...pendingDeletion, role: 'VIEWER' as const }, ['leave']],
  ])('%s sheh vetëm veprimet e veta', (_, tree, expected) => {
    const html = render(<MemberList tree={tree} members={members} />);
    const links = [...html.matchAll(/href="\/trees\/1\/(become-viewer|leave)"/g)];

    expect(links.map(([, action]) => action)).toEqual(expected);
  });

  test('një adresë e gabuar nuk arrin te list_members', async () => {
    rpc.mockResolvedValue({ data: [], error: null, status: 200 });

    expect(await readTreeMembers('abc')).toEqual({ error: 'errors.tree_not_found' });
    expect(rpc.mock.calls).toEqual([['my_trees']]);
  });
});

describe('heqja', () => {
  const remove = (tree: Tree, userId: string) =>
    render(<RemoveMember tree={tree} members={members} userId={userId} />);

  test('faqja vetëm pyet: hapja e saj nuk thërret asgjë', () => {
    const html = remove(owned, 'cena');

    expect(html).toContain('>Cena</strong> nuk do ta shohë më trungun <strong');
    expect(html).toContain(`>${sq.members.remove.submit}</button>`);
    expect(rpc).not.toHaveBeenCalled();
  });

  test('veprimi thërret revoke_viewer për këtë trung dhe këtë person', async () => {
    rpc.mockResolvedValue({ data: null, error: null, status: 204 });

    expect(await revokeViewer('1', 'cena')).toBeNull();
    expect(rpc.mock.calls).toEqual([['revoke_viewer', { p_tree_id: '1', p_user_id: 'cena' }]]);
  });

  test.each([
    ['shikuesi', viewed, 'cena', sq.errors.not_owner],
    ['një pronar tjetër', owned, 'besa', sq.errors.target_is_owner],
    ['dikush që nuk është anëtar', owned, 'nuk-ekziston', sq.errors.member_not_found],
  ])('%s: shpjegimi, pa buton', (_, tree, userId, reason) => {
    const html = remove(tree, userId);

    expect(html).toContain(reason);
    expect(html).not.toContain('<button');
  });

  test('një emër me shenja HTML shfaqet siç është', () => {
    const html = render(
      <RemoveMember
        tree={{ ...owned, name: 'A & B' }}
        members={[{ ...cena, name: '<strong>Cena</strong> <3 {{tree}}' }]}
        userId="cena"
      />,
    );

    expect(html).toContain('>&lt;strong&gt;Cena&lt;/strong&gt; &lt;3 {{tree}}</strong>');
    expect(html).toContain('>A &amp; B</strong>');
  });
});

describe.each([
  ['kalimi në shikues', BecomeViewer, becomeViewer, 'downgrade_self', sq.members.becomeViewer],
  ['largimi', LeaveTree, leaveTree, 'leave_tree', sq.members.leave],
])('%s', (_, Page, action, functionName, texts) => {
  test('faqja vetëm pyet: hapja e saj nuk thërret asgjë', () => {
    const html = render(<Page tree={owned} members={members} />);

    expect(html).toContain(`>${texts.submit}</button>`);
    expect(rpc).not.toHaveBeenCalled();
  });

  test('veprimi thërret funksionin e vet për këtë trung', async () => {
    rpc.mockResolvedValue({ data: null, error: null, status: 204 });

    expect(await action('1')).toBeNull();
    expect(rpc.mock.calls).toEqual([[functionName, { p_tree_id: '1' }]]);
  });

  test.each([
    ['pronari i fundit', owned, [agim, cena], sq.errors.last_owner],
    ['pronari në pritje të fshirjes', pendingDeletion, members, sq.errors.tree_read_only],
  ])('%s: shpjegimi, pa buton', (_, tree, treeMembers, reason) => {
    const html = render(<Page tree={tree} members={treeMembers} />);

    expect(html).toContain(reason);
    expect(html).not.toContain('<button');
  });
});

test('kalimi në shikues thotë qartë se nuk kthehesh vetë pronar', () => {
  expect(render(<BecomeViewer tree={owned} members={members} />)).toContain(
    '>Nuk mund të kthehesh vetë pronar.</strong>',
  );
});

test('shikuesi nuk kalon në shikues, por largohet edhe në pritje të fshirjes', () => {
  expect(render(<BecomeViewer tree={viewed} members={members} />)).toContain(sq.errors.not_owner);
  expect(
    render(<LeaveTree tree={{ ...pendingDeletion, role: 'VIEWER' }} members={members} />),
  ).toContain(`>${sq.members.leave.submit}</button>`);
});
