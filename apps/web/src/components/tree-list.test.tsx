import sq from '@family-tree/shared/locales/sq.json';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import '../i18n.ts';
import { toTree } from '../lib/trees.ts';
import { TreeList } from './tree-list.tsx';

const row = { id: '1', name: 'Familja', role: 'OWNER', deletion_due_at: null };

/** Tekstet e çdo trungu, një rresht për secilin. */
const listed = (...rows: Parameters<typeof toTree>[0][]) =>
  renderToStaticMarkup(<TreeList trees={rows.map(toTree)} />)
    .split('</li>')
    .slice(0, -1)
    .map((item) => [...item.matchAll(/<p[^>]*>([^<]*)<\/p>/g)].map(([, text]) => text));

test('pa asnjë trung shfaqet shpjegimi', () => {
  expect(renderToStaticMarkup(<TreeList trees={[]} />)).toContain(sq.trees.empty);
});

test('çdo trung tregon emrin dhe rolin në shqip', () => {
  expect(listed(row, { ...row, id: '2', name: 'Familja e nënës', role: 'VIEWER' })).toEqual([
    ['Familja', 'Pronar'],
    ['Familja e nënës', 'Shikues'],
  ]);
});

test('trungu në pritje të fshirjes tregon datën', () => {
  expect(listed({ ...row, deletion_due_at: '2027-01-24T12:00:00+00:00' })).toEqual([
    ['Familja', 'Pronar', 'Fshihet më 24 janar 2027. Vetëm për lexim.'],
  ]);
});
