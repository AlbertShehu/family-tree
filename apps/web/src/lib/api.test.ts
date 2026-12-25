import { expect, test } from 'vitest';
import { callApi } from './api.ts';

const failure = (status: number, message: string) =>
  Promise.resolve({ data: null, error: { message }, status });

test('kthen të dhënat', async () => {
  const response = Promise.resolve({ data: ['Agim'], error: null, status: 200 });
  expect(await callApi(response)).toEqual({ data: ['Agim'] });
});

test.each([
  [400, 'last_owner', 'errors.last_owner'],
  [401, 'JWT expired', 'errors.not_authenticated'],
  [0, 'TypeError: Failed to fetch', 'errors.offline'],
  [500, 'tekst i papritur nga serveri', 'errors.unknown'],
])('status %i me "%s" jep %s', async (status, message, error) => {
  expect(await callApi(failure(status, message))).toEqual({ error });
});
