import { profileSchema, validate } from '@family-tree/shared';
import sq from '@family-tree/shared/locales/sq.json';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import '../i18n.ts';
import { AgeConfirmation } from './age-confirmation.tsx';

const form = { displayName: 'Agim', language: 'sq' };

test('pa kutinë e shënuar, shfaqet shpjegimi dhe butoni "Dil"', () => {
  const { errors } = validate(profileSchema, { ...form, confirmsAge: false });
  expect(errors).toEqual({ confirmsAge: 'validation.age.required' });

  const html = renderToStaticMarkup(<AgeConfirmation error={errors?.confirmsAge} />);
  expect(html).toContain('Aplikacioni është vetëm për persona 18 vjeç e lart.');
  expect(html).toContain(sq.profile.complete.ageHelp);
  expect(html).toContain(`>${sq.auth.logOut}</button>`);
});

test('në fillim kutia nuk është e shënuar dhe nuk ka shpjegim', () => {
  const html = renderToStaticMarkup(<AgeConfirmation />);
  expect(html).not.toContain('checked');
  expect(html).not.toContain(sq.auth.logOut);
});

test('me kutinë e shënuar, formulari pranohet', () => {
  expect(validate(profileSchema, { ...form, confirmsAge: true }).errors).toBeUndefined();
});
