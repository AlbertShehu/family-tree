# Family Tree

Aplikacion privat për ruajtjen e historisë familjare ndër breza. Modeli i të dhënave është graf, që mbështet struktura familjare komplekse. MVP-ja është aplikacion web, në shqip, gjermanisht dhe anglisht.

## Gjendja

Faza 1 është e ndërtuar: llogaritë, profili, trungjet dhe anëtarët punojnë lokalisht dhe në cloud, me testet e tyre. Regjistrimet në cloud janë të mbyllura, dhe aty ka vetëm llogari prove. Personat dhe lidhjet familjare vijnë në Fazën 2A.

## Teknologjitë

- Frontend: React, Vite, TypeScript, i publikuar te Cloudflare Workers (static assets)
- Databaza, autentikimi dhe skedarët: Supabase (PostgreSQL), rajoni Frankfurt
- Worker: Node.js, Express, TypeScript
- Migrimet dhe testet e databazës: Supabase CLI, SQL, pgTAP
- Kontrolli i kodit: TypeScript, ESLint, Prettier, GitHub Actions

## Struktura

- `apps/web`: aplikacioni web
- `apps/worker`: worker-i për emailet, fotot dhe punët në prapavijë
- `packages/shared`: skemat e validimit, përkthimet dhe tipet e përbashkëta
- `supabase`: migrimet, testet dhe konfigurimi i databazës
- `tests/integration`: testet e integrimit përmes API-së
- `tests/e2e`: testet në shfletues me Playwright
- `tests/performance`: matjet me 10.000 persona, vetëm lokalisht
- `.github/workflows`: CI-ja

## Kërkesat

- Node.js 22, versioni 22.22 ose më i ri
- npm 10.9 (vjen me Node 22). Versionet e tjera refuzohen, sepse npm 11.5.2 e prish `package-lock.json`. Instalimi: `npm install -g npm@10.9.9`
- Git
- Docker Desktop, i nevojshëm për Supabase lokal. Duhet të jetë i hapur para `npx supabase start`.

## Instalimi

```bash
git clone git@github.com:AlbertShehu/family-tree.git
cd family-tree
npm ci
```

`npm ci` instalon saktësisht versionet e `package-lock.json` dhe nuk e ndryshon atë.

## Databaza lokale

```bash
npx supabase start     # nis Supabase-in lokal në Docker
npx supabase db reset  # ndërton databazën nga migrimet dhe seed.sql
npx supabase test db   # ekzekuton testet pgTAP
npx supabase stop      # ndal Supabase-in lokal
```

- Pas një klonimi të ri, ekzekuto gjithmonë `db reset`. Nëse në kompjuter ka të dhëna nga një kopje tjetër e projektit, `start` i rikthen ato nga Docker-i.
- Paralajmërimi `Analytics on Windows requires Docker daemon exposed` nuk ka dëm. Analitika lokale thjesht nuk punon.
- Studio lokale (http://127.0.0.1:54323) nuk ka fjalëkalim. Nise Supabase-in vetëm në rrjete të besuara dhe ndale me `stop` kur mbaron.
- Emailet lokale nuk dalin nga kompjuteri. I sheh te Mailpit: http://127.0.0.1:54324
- Shabllonet e emaileve janë te `supabase/templates`. Pas çdo ndryshimi atje ose te `config.jsonc`, ekzekuto `stop` dhe `start`.
- `seed.sql` krijon tri llogari sintetike për provë: `agim@example.test` dhe `besa@example.test` (Owner), `cena@example.test` (Viewer). Fjalëkalimi është `vetem-lokalisht` dhe vlen vetëm në databazën lokale.
- `Familja Prove` ka 27 persona të sajuar me të gjitha rastet që duhen provuar: të vdekur, të rritur, të mitur, moshë e panjohur, të kufizuar, dy martesa, katër prindër dhe një person në kosh. Agimi i sheh si Owner, Cena si Viewer.

## Aplikacioni web

```bash
npm run dev --workspace=apps/web    # http://localhost:5173
npm run build --workspace=apps/web  # krijon apps/web/dist
```

Variablat e mjedisit shkojnë te `apps/web/.env.local`. Emrat janë te `apps/web/.env.example`. Pa to, faqja tregon vetëm që aplikacioni është në ndërtim. Vlerat lokale i jep `npx supabase status`: `Project URL` dhe `Publishable`.

`VITE_TURNSTILE_SITE_KEY` ndez kontrollin CAPTCHA te hyrja, regjistrimi dhe fjalëkalimi i ri. Lokalisht mbetet bosh, dhe kontrolli është i fikur. Testet në shfletues përdorin një Turnstile të rremë dhe dështojnë kur një kërkesë e mbrojtur nuk ka token të ri.

## Komandat

- `npm run lint`: kontrollon kodin me ESLint
- `npm run format:check`: kontrollon formatimin me Prettier
- `npm run format`: formaton të gjithë skedarët
- `npm run gen:types`: gjeneron tipet nga databaza lokale. Ekzekutohet pas çdo migrimi që ndryshon `api`
- `npm run test:unit`: teston skemat, përkthimet dhe përputhjen e tyre me databazën, pa Supabase
- `npm run test:integration`: teston API-në me llogari sintetike. Kërkon Supabase lokal të ndezur dhe lë llogari prove, që i heq `npx supabase db reset`.
- `npm run test:performance`: krijon një trung sintetik me 10.000 persona dhe mat leximet, 100 herë për çdo rast. Nuk ekzekutohet në CI. Trungun e heq `npx supabase db reset`.
- `npm run test:e2e`: ndërton aplikacionin dhe e provon në Chromium me Playwright. Kërkon Supabase lokal të ndezur dhe portin 5173 të lirë, prandaj `npm run dev` duhet të jetë i ndalur. Një herë për çdo version të Playwright-it duhet `npx playwright install --only-shell chromium`. Regjistrimi i një testi të dështuar hapet me `npx playwright show-trace <skedari trace.zip>`.

## Rrjedha e punës

Dega `main` është e mbrojtur. Ndryshimet hyjnë vetëm përmes pull request-it, dhe vetëm kur CI-ja është e gjelbër.

1. `git switch -c <tipi>/<pershkrimi>`, p.sh. `feat/person-form`
2. Commit-e sipas Conventional Commits: `feat`, `fix`, `test`, `docs`, `chore`, `ci`, me fushë si `(web)` ose `(db)`
3. `git push -u origin <dega>` dhe hap një pull request te `main`
4. Prit që CI-ja të dalë e gjelbër: lint, format, build dhe testet e databazës
5. Bashkoje me **Squash and merge** dhe fshi degën
6. Lokalisht: `git switch main`, `git pull`, `git branch -D <dega>`

## Deploy

Çdo merge te `main` publikohet automatikisht te Cloudflare Workers: https://family-tree-web.shehus722.workers.dev

Konfigurimi është te `apps/web/wrangler.jsonc`.

Header-at e sigurisë, bashkë me CSP-në, janë te `apps/web/public/_headers`. CSP-ja lejon vetëm skedarët tanë, projektin tonë në Supabase dhe Turnstile, prandaj çdo shërbim i ri duhet shtuar aty. Testet në shfletues ekzekutohen me të njëjtën CSP dhe dështojnë kur ajo bllokon diçka. Për t'i parë siç i dërgon Cloudflare: `npx wrangler dev` te `apps/web`, pas build-it.

Variablat e build-it vendosen te Cloudflare, me të njëjtët emra si te `apps/web/.env.example`. Vlerat `VITE_` përfundojnë në shfletues, prandaj aty shkojnë vetëm URL-ja e Supabase, publishable key dhe site key i Turnstile. Asnjë secret key.

## Migrimet në cloud

Projekti në cloud është `family-tree-dev` (Frankfurt). Databaza në cloud ndryshon vetëm përmes migrimeve në këtë repo, kurrë me dorë në panel.

```bash
npx supabase login
npx supabase link --project-ref jonbdvtbbljylfjpeoiz
npx supabase db push --remote --dry-run  # gjithmonë së pari
npx supabase db push --remote
```

Mos përdor kurrë `--include-seed`. Ai do të krijonte në cloud llogari me fjalëkalim publik.

### Konfigurimi i Auth në cloud

`supabase/config.jsonc` vlen për databazën lokale. Mos ekzekuto `supabase config push` ose `config pull`: i pari do të dërgonte në cloud vlera lokale, p.sh. `site_url`, dhe i dyti do të mbishkruante skedarin.

Këto vlera vendosen me dorë te **Authentication** në panel dhe kontrollohen me `npx supabase config diff`, që vetëm lexon:

| Vlera                     | Cloud                                           |
| ------------------------- | ----------------------------------------------- |
| `enable_confirmations`    | `true`                                          |
| `minimum_password_length` | 10                                              |
| `otp_length`              | 10                                              |
| `max_frequency`           | 60 sekonda                                      |
| `site_url`                | `https://family-tree-web.shehus722.workers.dev` |
| `enable_signup`           | `false`. Hapet vetëm për prova                  |
| `captcha`                 | `true`, Turnstile                               |

CAPTCHA ndizet te **Attack Protection**. Secret key i Turnstile kalon nga paneli i Cloudflare direkt në atë të Supabase dhe nuk ruhet askund tjetër. Widget-i `family-tree-dev` pranon vetëm adresën tonë publike. Turnstile ngec kur DevTools është i hapur, prandaj hyrja në cloud provohet me DevTools të mbyllur.

### Emailet në cloud

Emailet e Auth dërgohen me SMTP përmes MailerSend. Vlerat vendosen me dorë te **Authentication**, **Emails**, **SMTP Settings**:

| Vlera       | Cloud                                                    |
| ----------- | -------------------------------------------------------- |
| Host, porti | `smtp.mailersend.net`, 587                               |
| Dërguesi    | Family Tree, `no-reply@` te domeni i provës              |
| Përdoruesi  | `family-tree-auth` te MailerSend, vetëm për këtë projekt |
| Fjalëkalimi | Vetëm në panelin e Supabase. Kur humb, krijohet i ri     |

- Domeni i provës dërgon deri në 100 emaile, vetëm te dy marrës. Para se të ftohet dikush tjetër duhet domeni ynë.
- Te domeni në MailerSend, çdo ndjekje qëndron e fikur. "Track clicks" i rishkruan linqet, dhe "Track content" ruan emailin bashkë me token-in.
- Kur ndryshon një shabllon te `supabase/templates`, kopjohet me dorë te **Templates**, bashkë me subject-in: `confirmation.html` te "Confirm sign up", `recovery.html` te "Reset password" dhe `existing-account.html` te "Magic link". `config diff` i tregon subject-et. Përmbajtja kontrollohet me një email prove.

## Siguria

- Asnjë sekret, fjalëkalim ose çelës privat nuk ruhet në këtë repo. GitHub-i bllokon sekretet me push protection.
- Variablat e mjedisit shkojnë te skedarët `.env.local`, që Git i injoron. Skedarët `.env.example` tregojnë vetëm emrat e variablave.
- Frontend-i përdor vetëm publishable key-in. Secret key-i nuk del kurrë jashtë serverit.
- Deri në kontrollin ligjor përdoren vetëm të dhëna sintetike.
