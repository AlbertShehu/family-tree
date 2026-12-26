import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { local } from '../integration/helpers';

const CLOUD_URL = 'https://jonbdvtbbljylfjpeoiz.supabase.co';

/**
 * Header-at e apps/web/public/_headers, që testet të ekzekutohen me të njëjtën CSP si në cloud.
 * Ndryshon vetëm adresa e Supabase.
 */
export function readHeaders() {
  const file = readFileSync(join(__dirname, '../../apps/web/public/_headers'), 'utf8');
  if (!file.includes(CLOUD_URL)) {
    throw new Error(`_headers nuk e lejon ${CLOUD_URL}`);
  }

  const lines = file.split('\n').filter((line) => line.startsWith('  '));
  return Object.fromEntries(
    lines.map((line) => {
      const [, name, value] = /^ {2}([\w-]+): (.+)$/.exec(line)!;
      return [name!, value!.replace(CLOUD_URL, local.url)];
    }),
  );
}
