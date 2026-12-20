# Family Tree

Aplikacion privat për ruajtjen e historisë familjare ndër breza. Modeli i të dhënave është graf, që mbështet struktura familjare komplekse. MVP-ja është aplikacion web, në shqip, gjermanisht dhe anglisht.

## Gjendja

Faza 0: themelet e projektit. Ende nuk ka kod aplikacioni.

## Teknologjitë

- Frontend: React, Vite, TypeScript
- Databaza, autentikimi dhe skedarët: Supabase (PostgreSQL), rajoni Frankfurt
- Worker: Node.js, Express, TypeScript
- Migrimet dhe testet e databazës: Supabase CLI, SQL, pgTAP
- Kontrolli i kodit: TypeScript, ESLint, Prettier

## Struktura

- `apps/web`: aplikacioni web
- `apps/worker`: worker-i për emailet, fotot dhe punët në prapavijë
- `packages/shared`: tipet dhe konstantet e përbashkëta
- `supabase`: migrimet, testet dhe konfigurimi i databazës

## Kërkesat

- Node.js 22, versioni 22.18 ose më i ri
- npm 11
- Git
- Docker Desktop, i nevojshëm për Supabase lokal

## Instalimi

Klono repo-n dhe hyr në folder:

```bash
git clone git@github.com:AlbertShehu/family-tree.git
cd family-tree
```

Instalo varësitë:

```bash
npm install
```

## Komandat

- `npm run lint`: kontrollon kodin me ESLint
- `npm run format:check`: kontrollon formatimin me Prettier
- `npm run format`: formaton të gjithë skedarët

## Siguria

- Asnjë sekret, fjalëkalim ose çelës privat nuk ruhet në këtë repo.
- Variablat e mjedisit shkojnë te skedarët `.env.local`, që Git i injoron. Skedarët `.env.example` tregojnë vetëm emrat e variablave.
- Deri në kontrollin ligjor përdoren vetëm të dhëna sintetike.
