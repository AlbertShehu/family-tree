import { execFileSync, execSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';

/** Lexon adresën dhe publishable key-in e Supabase-it lokal. Asnjë çelës nuk ruhet në repo. */
function readLocalSupabase() {
  const output = execSync('npx supabase status -o env', {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  const read = (name: string) => {
    const value = new RegExp(`^${name}="?([^"\\r\\n]+)"?`, 'm').exec(output)?.[1];
    if (!value) {
      throw new Error(`${name} mungon te "supabase status". Nise me: npx supabase start`);
    }
    return value;
  };

  const url = read('API_URL');

  // Këto teste krijojnë llogari, prandaj nuk lejohen kurrë jashtë kompjuterit
  if (!['127.0.0.1', 'localhost'].includes(new URL(url).hostname)) {
    throw new Error(`Testet e integrimit punojnë vetëm lokalisht, jo te ${url}`);
  }

  return {
    url,
    publishableKey: read('PUBLISHABLE_KEY'),
    secretKey: read('SECRET_KEY'),
    mailpitUrl: read('MAILPIT_URL'),
  };
}

export const local = readLocalSupabase();

/** Një klient i ri pa hyrje, si një vizitor. */
export function visitor() {
  return createClient(local.url, local.publishableKey, {
    db: { schema: 'api' },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

export type Client = ReturnType<typeof visitor>;

/** Klienti me secret key, si worker-i i ardhshëm. Punon me rolin service_role. */
export function serviceRole() {
  return createClient(local.url, local.secretKey, {
    db: { schema: 'api' },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/**
 * Krijon një llogari sintetike me email të konfirmuar, pa dërguar email.
 * Klienti i kthyer është i kyçur me JWT të vërtetë. Regjistrimi i vërtetë provohet te auth.test.ts.
 */
export async function createAccount() {
  const client = visitor();
  const email = `test-${randomUUID()}@example.test`;
  const password = randomUUID();

  const created = await serviceRole().auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  });
  if (created.error) {
    throw created.error;
  }

  const { data, error } = await client.auth.signInWithPassword({ email, password });
  if (error) {
    throw error;
  }

  return { client, email, password, userId: data.user.id };
}

/** Thërret një funksion të api dhe kthen rezultatin. Dështon kur funksioni jep gabim. */
export async function call(client: Client, name: string, args: Record<string, unknown> = {}) {
  const { data, error } = await client.rpc(name, args);

  if (error) {
    throw new Error(`${name}: ${error.message}`);
  }
  return data as unknown;
}

/** Krijon një llogari dhe ia plotëson profilin. */
export async function createAccountWithProfile(displayName: string) {
  const account = await createAccount();

  await call(account.client, 'complete_profile', {
    p_display_name: displayName,
    p_language: 'sq',
    p_confirms_age: true,
  });

  return account;
}

/**
 * Ekzekuton SQL drejtpërdrejt në databazën lokale, vetëm për të përgatitur gjendje
 * që api nuk i krijon dot ende, p.sh. një Owner të dytë pa ftesë.
 */
export function prepareWithSql(sql: string) {
  execFileSync(
    'docker',
    ['exec', '-i', 'supabase_db_family-tree', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1'],
    { input: sql, stdio: ['pipe', 'ignore', 'pipe'] },
  );
}
