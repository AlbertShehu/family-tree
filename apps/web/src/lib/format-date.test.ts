import i18next from 'i18next';
import { expect, test } from 'vitest';
import '../i18n.ts';
import { formatDate } from './format-date.ts';

test('të dymbëdhjetë muajt dalin si te standardi i shqipes', () => {
  // Node e njeh shqipen edhe kur shfletuesi nuk e njeh, prandaj shërben si krahasim
  const standard = new Intl.DateTimeFormat('sq', { dateStyle: 'long' });
  const dates = Array.from({ length: 12 }, (_, month) => new Date(2027, month, 24, 12));

  expect(dates.map((date) => formatDate(i18next.t, date))).toEqual(
    dates.map((date) => standard.format(date)),
  );
});
