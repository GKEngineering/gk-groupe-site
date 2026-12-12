-- ════════════════════════════════════════════════════════════════
--  GK Groupe inc — Liste d'attente des nouveaux services
--  Le formulaire de l'accueil (visiteur non connecté) appelle inscrire_attente().
--  Personne ne peut lire la table sauf l'admin (onglet « Liste d'attente »).
--  À lancer après schema.sql (utilise is_admin). Relançable sans danger.
-- ════════════════════════════════════════════════════════════════

create table if not exists public.liste_attente (
  id          uuid primary key default gen_random_uuid(),
  service     text not null check (service in ('service_auto','detaillage','jardinage','deneigement','maritime')),
  courriel    text not null check (char_length(courriel) <= 254 and courriel ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  avise_at    timestamptz,
  created_at  timestamptz not null default now()
);

-- Une seule inscription par courriel et par service.
create unique index if not exists liste_attente_unique on public.liste_attente (service, lower(courriel));

alter table public.liste_attente enable row level security;
-- Défense en profondeur : un visiteur anonyme n'a aucun droit direct sur la table.
revoke all on public.liste_attente from anon;

-- Aucune politique d'insertion : le public passe seulement par inscrire_attente().
drop policy if exists "attente: admin" on public.liste_attente;
create policy "attente: admin" on public.liste_attente for all
  using (public.is_admin()) with check (public.is_admin());

create or replace function public.inscrire_attente(p_service text, p_courriel text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_courriel text := lower(trim(p_courriel));
begin
  if p_service not in ('service_auto','detaillage','jardinage','deneigement','maritime') then
    raise exception 'Service inconnu';
  end if;
  if v_courriel is null or char_length(v_courriel) > 254 or v_courriel !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Courriel invalide';
  end if;
  -- Frein anti-robot : au plus 200 inscriptions par heure pour tout le site.
  if (select count(*) from public.liste_attente where created_at > now() - interval '1 hour') >= 200 then
    raise exception 'Trop de demandes, réessayez plus tard';
  end if;
  insert into public.liste_attente (service, courriel) values (p_service, v_courriel)
  on conflict (service, lower(courriel)) do nothing;
end;
$$;

revoke all on function public.inscrire_attente(text, text) from public;
grant execute on function public.inscrire_attente(text, text) to anon, authenticated;
