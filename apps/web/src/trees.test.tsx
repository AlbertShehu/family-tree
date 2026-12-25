import sq from '@family-tree/shared/locales/sq.json';
import type { ReactNode } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router';
import { describe, expect, test } from 'vitest';
import { TreeList } from './components/tree-list.tsx';
import './i18n.ts';
import { toTree } from './lib/trees.ts';
import { RenameTree } from './pages/rename-tree.tsx';
import { TreeDetails } from './pages/tree.tsx';

const row = { id: '1', name: 'Familja', role: 'OWNER', deletion_due_at: null };
const dueAt = '2027-01-24T12:00:00+00:00';
const deletionNotice = 'Fshihet më 24 janar 2027. Vetëm për lexim.';

const owned = toTree(row);
const viewed = toTree({ ...row, role: 'VIEWER' });
const pendingDeletion = toTree({ ...row, deletion_due_at: dueAt });

const render = (page: ReactNode) => renderToStaticMarkup(<MemoryRouter>{page}</MemoryRouter>);

describe('lista', () => {
  /** Tekstet e çdo trungu, një rresht për secilin. */
  const listed = (...rows: Parameters<typeof toTree>[0][]) =>
    render(<TreeList trees={rows.map(toTree)} />)
      .split('</li>')
      .slice(0, -1)
      .map((item) => [...item.matchAll(/<p[^>]*>([^<]*)<\/p>/g)].map(([, text]) => text));

  test('pa asnjë trung shfaqet shpjegimi', () => {
    expect(render(<TreeList trees={[]} />)).toContain(sq.trees.empty);
  });

  test('çdo trung tregon emrin dhe rolin në shqip', () => {
    expect(listed(row, { ...row, id: '2', name: 'Familja e nënës', role: 'VIEWER' })).toEqual([
      ['Familja', 'Pronar'],
      ['Familja e nënës', 'Shikues'],
    ]);
  });

  test('trungu në pritje të fshirjes tregon datën', () => {
    expect(listed({ ...row, deletion_due_at: dueAt })).toEqual([
      ['Familja', 'Pronar', deletionNotice],
    ]);
  });

  test('çdo trung hapet nga lista', () => {
    expect(render(<TreeList trees={[owned]} />)).toContain('href="/trees/1"');
  });
});

describe('ndryshimi i emrit', () => {
  test('pronari e sheh butonin, dhe fusha ka emrin aktual', () => {
    expect(render(<TreeDetails tree={owned} />)).toContain('href="/trees/1/rename"');
    expect(render(<RenameTree tree={owned} />)).toMatch(/<input[^>]*value="Familja"/);
  });

  test.each([
    ['shikuesi', viewed, sq.errors.not_owner],
    ['trungu në pritje të fshirjes', pendingDeletion, sq.errors.tree_read_only],
  ])('%s: pa buton, dhe adresa e drejtpërdrejtë shpjegon pse', (_, tree, reason) => {
    expect(render(<TreeDetails tree={tree} />)).not.toContain('/rename');

    const page = render(<RenameTree tree={tree} />);
    expect(page).toContain(reason);
    expect(page).not.toContain('<form');
  });
});

test('faqja e trungut tregon rolin tim dhe datën e fshirjes', () => {
  expect(render(<TreeDetails tree={viewed} />)).toContain(sq.trees.yourRole.VIEWER);
  expect(render(<TreeDetails tree={owned} />)).not.toContain('Fshihet');
  expect(render(<TreeDetails tree={pendingDeletion} />)).toContain(deletionNotice);
});
