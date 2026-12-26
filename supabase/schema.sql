-- ════════════════════════════════════════════════════════════════
--  GK Groupe inc — Espace client
--  À coller dans Supabase > SQL Editor > New query, puis « Run ».
--  Le script peut être relancé sans danger.
-- ════════════════════════════════════════════════════════════════


-- ── PROFILS CLIENTS ─────────────────────────────────────────────
-- Une ligne par compte, créée automatiquement à l'inscription.
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text,
  nom_complet text,
  telephone   text,
  is_admin    boolean not null default false,
  created_at  timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, nom_complet, telephone)
  -- full_name / name : nom fourni par Google (voir oauth.sql)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'nom_complet', new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
          new.raw_user_meta_data->>'telephone')
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false);
$$;


-- ── RÉSERVATIONS ────────────────────────────────────────────────
create table if not exists public.reservations (
  id          uuid primary key default gen_random_uuid(),
  client_id   uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  service     text not null check (service in ('livraison','demenagement','menage','service_auto','detaillage')),
  date_souhaitee date not null,
  plage_horaire  text not null check (plage_horaire in ('matin','apres_midi','soir')),
  adresse     text not null,
  details     text,
  statut      text not null default 'en_attente'
              check (statut in ('en_attente','confirmee','refusee','terminee','annulee')),
  created_at  timestamptz not null default now()
);

-- Véhicule (service auto et détaillage seulement).
alter table public.reservations add column if not exists vehicule_annee  smallint;
alter table public.reservations add column if not exists vehicule_marque text;
alter table public.reservations add column if not exists vehicule_modele text;

-- Réponse de GK Groupe au client (visible dans son espace) + statut « refusée ».
alter table public.reservations add column if not exists reponse_admin text;
alter table public.reservations add column if not exists repondu_at    timestamptz;
alter table public.reservations drop constraint if exists reservations_statut_check;
alter table public.reservations add constraint reservations_statut_check
  check (statut in ('en_attente','confirmee','refusee','terminee','annulee'));

-- Entretien ménager (GK Cleaning Services), ajouté le 2026-12-12.
alter table public.reservations drop constraint if exists reservations_service_check;
alter table public.reservations add constraint reservations_service_check
  check (service in ('livraison','demenagement','menage','service_auto','detaillage'));

-- Square : paiement (lien Square Checkout) et rendez-vous dans l'agenda Square Appointments.
-- Ces colonnes sont remplies uniquement par les fonctions supabase/functions/square*.
alter table public.reservations add column if not exists paiement_montant  numeric(10,2);
alter table public.reservations add column if not exists paiement_url      text;
alter table public.reservations add column if not exists paiement_statut   text
  check (paiement_statut in ('en_attente','payee'));
alter table public.reservations add column if not exists square_order_id   text;
alter table public.reservations add column if not exists square_booking_id text unique;
alter table public.reservations add column if not exists rdv_debut         timestamptz;


-- ── SOUMISSIONS ET FACTURES ─────────────────────────────────────
-- fichier = chemin du PDF dans le bucket « documents », sous la forme
-- <id du client>/<nom du fichier>.pdf
create table if not exists public.documents (
  id          uuid primary key default gen_random_uuid(),
  client_id   uuid not null references public.profiles(id) on delete cascade,
  type        text not null check (type in ('soumission','facture')),
  numero      text not null,
  titre       text not null,
  montant     numeric(10,2),
  statut      text not null default 'envoyee'
              check (statut in ('envoyee','acceptee','refusee','payee','en_retard')),
  date_doc    date not null default current_date,
  fichier     text,
  created_at  timestamptz not null default now()
);


-- ── LIVRAISONS (SUIVI) ──────────────────────────────────────────
create table if not exists public.livraisons (
  id           uuid primary key default gen_random_uuid(),
  client_id    uuid references public.profiles(id) on delete set null,
  numero_suivi text not null unique,
  destination  text not null,
  statut       text not null default 'recue'
               check (statut in ('recue','en_preparation','en_route','livree','probleme')),
  date_prevue  date,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table if not exists public.livraison_etapes (
  id           bigint generated always as identity primary key,
  livraison_id uuid not null references public.livraisons(id) on delete cascade,
  statut       text not null,
  note         text,
  created_at   timestamptz not null default now()
);

-- Chaque changement de statut ajoute automatiquement une étape à l'historique.
create or replace function public.log_livraison_etape()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.statut is distinct from old.statut then
    insert into public.livraison_etapes (livraison_id, statut) values (new.id, new.statut);
    new.updated_at := now();
  end if;
  return new;
end $$;

drop trigger if exists livraisons_etape_ins on public.livraisons;
create trigger livraisons_etape_ins after insert on public.livraisons
  for each row execute function public.log_livraison_etape();
drop trigger if exists livraisons_etape_upd on public.livraisons;
create trigger livraisons_etape_upd before update on public.livraisons
  for each row execute function public.log_livraison_etape();


-- ── SÉCURITÉ (Row Level Security) ───────────────────────────────
-- Un client ne voit que SES données. Un admin (profiles.is_admin = true) voit tout.
alter table public.profiles         enable row level security;
alter table public.reservations     enable row level security;
alter table public.documents        enable row level security;
alter table public.livraisons       enable row level security;
alter table public.livraison_etapes enable row level security;

drop policy if exists "profil: lecture" on public.profiles;
create policy "profil: lecture" on public.profiles for select
  using (id = auth.uid() or public.is_admin());
drop policy if exists "profil: modif" on public.profiles;
create policy "profil: modif" on public.profiles for update
  using (id = auth.uid() or public.is_admin())
  with check (public.is_admin() or (id = auth.uid() and is_admin = false));

drop policy if exists "resa: lecture" on public.reservations;
create policy "resa: lecture" on public.reservations for select
  using (client_id = auth.uid() or public.is_admin());
drop policy if exists "resa: creation" on public.reservations;
create policy "resa: creation" on public.reservations for insert
  with check (client_id = auth.uid() and statut = 'en_attente');
drop policy if exists "resa: admin" on public.reservations;
create policy "resa: admin" on public.reservations for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "docs: lecture" on public.documents;
create policy "docs: lecture" on public.documents for select
  using (client_id = auth.uid() or public.is_admin());
drop policy if exists "docs: admin" on public.documents;
create policy "docs: admin" on public.documents for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "livr: lecture" on public.livraisons;
create policy "livr: lecture" on public.livraisons for select
  using (client_id = auth.uid() or public.is_admin());
drop policy if exists "livr: admin" on public.livraisons;
create policy "livr: admin" on public.livraisons for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "etapes: lecture" on public.livraison_etapes;
create policy "etapes: lecture" on public.livraison_etapes for select
  using (public.is_admin() or exists (
    select 1 from public.livraisons l where l.id = livraison_id and l.client_id = auth.uid()));
drop policy if exists "etapes: admin" on public.livraison_etapes;
create policy "etapes: admin" on public.livraison_etapes for all
  using (public.is_admin()) with check (public.is_admin());


-- ── FONCTIONS APPELÉES PAR LE SITE ──────────────────────────────
-- annuler_reservation (annulation par le client) et suivre_livraison (suivi public par numéro)
-- sont définies UNE seule fois, dans securite.sql : lancer securite.sql après ce fichier.


-- ── STOCKAGE DES PDF (soumissions / factures) ───────────────────
insert into storage.buckets (id, name, public)
values ('documents', 'documents', false)
on conflict (id) do nothing;

drop policy if exists "pdf: lecture client" on storage.objects;
create policy "pdf: lecture client" on storage.objects for select
  using (bucket_id = 'documents'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
drop policy if exists "pdf: admin" on storage.objects;
create policy "pdf: admin" on storage.objects for all
  using (bucket_id = 'documents' and public.is_admin())
  with check (bucket_id = 'documents' and public.is_admin());
