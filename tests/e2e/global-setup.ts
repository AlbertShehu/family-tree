import { connect } from 'node:net';
import { join } from 'node:path';
import { build, preview } from 'vite';
import { local } from '../integration/helpers';
import { readHeaders } from './headers';

// Linket e emaileve çojnë te kjo adresë (site_url te supabase/config.jsonc)
const PORT = 5173;
export const APP_URL = `http://localhost:${PORT}`;

/** Kontrollon IPv4 dhe IPv6, sepse Vite mund të dëgjojë vetëm te njëra. */
async function isPortInUse() {
  const answers = await Promise.all(
    ['127.0.0.1', '::1'].map(
      (host) =>
        new Promise<boolean>((resolve) => {
          const socket = connect({ host, port: PORT });
          const finish = (inUse: boolean) => {
            socket.destroy();
            resolve(inUse);
          };
          socket.once('connect', () => finish(true));
          socket.once('error', () => finish(false));
        }),
    ),
  );
  return answers.includes(true);
}

/** Ndërton aplikacionin për Supabase-in lokal dhe e shërben gjatë testeve. */
export default async function globalSetup() {
  // Një server që është tashmë i ndezur mund të shërbejë kod tjetër, prandaj nuk përdoret kurrë
  if (await isPortInUse()) {
    throw new Error(
      `Porti ${PORT} është i zënë, ndoshta nga "npm run dev". Ndale atë server (Ctrl+C) dhe nisi testet përsëri.`,
    );
  }

  // Këto kanë përparësi ndaj apps/web/.env.local
  process.env.VITE_SUPABASE_URL = local.url;
  process.env.VITE_SUPABASE_PUBLISHABLE_KEY = local.publishableKey;
  // Ndez kontrollin CAPTCHA te faqja. Skriptin e Turnstile e zëvendëson captcha.ts.
  process.env.VITE_TURNSTILE_SITE_KEY = 'site-key-prove';

  const app = {
    root: join(__dirname, '../../apps/web'),
    logLevel: 'error' as const,
    // Dosje më vete, që apps/web/dist të mos preket
    build: { outDir: join(__dirname, 'dist'), emptyOutDir: true },
  };
  await build(app);
  const server = await preview({
    ...app,
    preview: { port: PORT, strictPort: true, headers: readHeaders() },
  });

  return () => server.close();
}
