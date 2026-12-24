-- Migrimi bazë i Fazës 1.

-- 1. Rolet. Asnjëri nuk ka login ose fjalëkalim.

-- Zotëron tabelat dhe funksionet
create role app_owner nologin nobypassrls;

-- Shkruan në audit log
create role audit_writer nologin nobypassrls;

-- Worker-i dhe punët e sistemit
create role app_system nologin nobypassrls;

-- Skriptet e operatorit
create role app_admin nologin nobypassrls;

-- Migrimet ekzekutohen nga postgres, që duhet të krijojë objekte për këto dy role
grant app_owner, audit_writer to postgres with inherit true, set true;

-- 2. Skemat. Vetëm api ekspozohet te Data API.

-- Funksionet që thërret React
alter schema api owner to app_owner;

-- Tabelat e aplikacionit dhe funksionet ndihmëse
create schema app authorization app_owner;

-- Funksionet për worker-in dhe pg_cron
create schema system authorization app_owner;

-- Funksionet e operatorit
create schema admin authorization app_owner;

-- Audit log-u
create schema audit;

-- Log-u i sigurisë
create schema security;

-- 3. Funksionet e reja nuk ekzekutohen nga askush pa një grant të qartë.
-- Pa "in schema", sepse një revoke për skemë nuk e heq të drejtën globale të PUBLIC.
alter default privileges for role postgres, app_owner, audit_writer
  revoke execute on functions from public;

-- 4. API-ja GraphQL nuk përdoret.
-- "if exists", sepse zgjerimi mund të mungojë në disa mjedise.
drop extension if exists pg_graphql;
