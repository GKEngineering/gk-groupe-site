-- ════════════════════════════════════════════════════════════════
--  GK Groupe inc — Soumissions en ligne
--  Le client fait une demande → l'admin la complète (lignes, taxes) et l'envoie
--  → le client la voit, la télécharge en PDF et l'accepte ou la refuse.
--  À lancer après schema.sql (utilise profiles et is_admin). Relançable sans danger.
-- ════════════════════════════════════════════════════════════════

create table if not exists public.soumissions (
  id            uuid primary key default gen_random_uuid(),
  numero        bigint generated always as identity,
  client_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  service       text not null check (service in ('livraison','demenagement','menage','service_auto','detaillage','autre')),
  description   text not null,
  adresse       text,
  date_souhaitee date,
  vehicule_annee  smallint,
  vehicule_marque text,
  vehicule_modele text,
  statut        text not null default 'demandee'
                check (statut in ('demandee','envoyee','acceptee','refusee','annulee')),
  -- Rempli par GK Groupe : [{ "description": "...", "quantite": 1, "prix": 120.00 }]
  lignes        jsonb not null default '[]'::jsonb,
  taxes         boolean not null default true,   -- TPS 5 % + TVQ 9,975 %
  total         numeric(10,2),
  note_admin    text,
  valide_jusqu  date,
  envoyee_at    timestamptz,
  repondue_at   timestamptz,
  created_at    timestamptz not null default now()
);

alter table public.soumissions enable row level security;

-- Entretien ménager (GK Cleaning Services), ajouté le 2026-12-12.
alter table public.soumissions drop constraint if exists soumissions_service_check;
alter table public.soumissions add constraint soumissions_service_check
  check (service in ('livraison','demenagement','menage','service_auto','detaillage','autre'));

drop policy if exists "soum: lecture" on public.soumissions;
create policy "soum: lecture" on public.soumissions for select
  using (client_id = auth.uid() or public.is_admin());
-- Le client crée seulement une demande vide (sans prix).
drop policy if exists "soum: demande" on public.soumissions;
create policy "soum: demande" on public.soumissions for insert
  with check (client_id = auth.uid() and statut = 'demandee' and lignes = '[]'::jsonb and total is null and note_admin is null);
drop policy if exists "soum: admin" on public.soumissions;
create policy "soum: admin" on public.soumissions for all
  using (public.is_admin()) with check (public.is_admin());

-- Divisions cochées dans GK SERVICE (une soumission peut en concerner plusieurs), ajouté le 2026-12-20.
-- Seul l'admin les remplit : le déclencheur soumissions_colonnes_admin (securite.sql) les vide pour un client.
alter table public.soumissions add column if not exists divisions text[];
alter table public.soumissions drop constraint if exists soumissions_divisions_check;
alter table public.soumissions add constraint soumissions_divisions_check
  check (divisions is null or divisions <@ array['livraison','demenagement','menage','service_auto','detaillage','jardinage','deneigement','maritime']::text[]);

-- La réponse du client (repondre_soumission) est définie dans securite.sql : lancer securite.sql ensuite.
