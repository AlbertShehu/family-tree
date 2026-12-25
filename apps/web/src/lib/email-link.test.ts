import { expect, test } from 'vitest';
import { readEmailLink } from './email-link.ts';

test.each(['signup', 'recovery'] as const)('lexon linkun "%s"', (type) => {
  expect(readEmailLink(`#token_hash=abc123&type=${type}`)).toEqual({ tokenHash: 'abc123', type });
});

test.each([
  '',
  '#',
  '#type=signup',
  '#token_hash=&type=signup',
  '#token_hash=abc123',
  '#token_hash=abc123&type=email',
  '#token_hash=abc123&type=magiclink',
  '#token_hash=abc123&type=invite',
  '#access_token=abc123&refresh_token=xyz&type=signup',
])('refuzon "%s"', (hash) => {
  expect(readEmailLink(hash)).toBeNull();
});
