-- ════════════════════════════════════════════════════════════════
--  GK Groupe inc — Correctifs de sécurité (novembre 2026)
--  À coller dans Supabase > SQL Editor > New query, puis « Run ».
--  À lancer APRÈS schema.sql, soumissions.sql et factures.sql. Relançable sans danger.
--  Seul endroit où sont définies les fonctions appelées par le site (annuler_reservation,
--  repondre_soumission, suivre_livraison) : ne pas les recopier ailleurs.
-- ════════════════════════════════════════════════════════════════


-- ── 0. Raison d'annulation (choisie par le client dans l'espace client, facultative) ──
alter table public.reservations add column if not exists annulation_raison text;
alter table public.reservations drop constraint if exists reservations_annulation_raison_check;
alter table public.reservations add constraint reservations_annulation_raison_check
  check (annulation_raison is null
         or annulation_raison in ('date_changee', 'moins_cher', 'autre_fournisseur', 'plus_besoin', 'autre'));


-- ── 0 bis. Divisions choisies dans GK SERVICE à la planification (ajouté le 2026-12-20) ──
alter table public.reservations add column if not exists divisions text[];
alter table public.reservations drop constraint if exists reservations_divisions_check;
alter table public.reservations add constraint reservations_divisions_check
  check (divisions is null or divisions <@ array['livraison','demenagement','menage','service_auto','detaillage','jardinage','deneigement','maritime']::text[]);


-- ── 1. Réservations : un client ne peut pas remplir les colonnes réservées à GK Groupe ──
-- Sans ce trigger, un client pouvait créer (via l'API) une réservation déjà « payée »,
-- avec un faux message de GK Groupe ou un faux lien de paiement.
create or replace function public.reservations_colonnes_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;
  -- Le formulaire bloque les dates passées, mais seulement dans le navigateur.
  if new.date_souhaitee < (now() at time zone 'America/Toronto')::date then
    raise exception 'La date souhaitée est déjà passée.';
  end if;
  new.statut            := 'en_attente';
  new.paiement_montant  := null;
  new.paiement_url      := null;
  new.paiement_statut   := null;
  new.square_order_id   := null;
  new.square_booking_id := null;
  new.rdv_debut         := null;
  new.reponse_admin     := null;
  new.repondu_at        := null;
  new.creee_par_admin   := false;
  new.client_nom        := null;
  new.client_telephone  := null;
  new.client_courriel   := null;
  new.annulation_raison := null;
  new.divisions         := null;
  new.created_at        := now();
  return new;
end $$;

drop trigger if exists reservations_colonnes_admin on public.reservations;
create trigger reservations_colonnes_admin before insert on public.reservations
  for each row execute function public.reservations_colonnes_admin();


-- ── 2. Soumissions : même protection pour une demande créée par un client ──
create or replace function public.soumissions_colonnes_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;
  new.statut       := 'demandee';
  new.lignes       := '[]'::jsonb;
  new.taxes        := true;
  new.total        := null;
  new.note_admin   := null;
  new.valide_jusqu := null;
  new.envoyee_at   := null;
  new.repondue_at  := null;
  new.divisions    := null;
  new.created_at   := now();
  return new;
end $$;

drop trigger if exists soumissions_colonnes_admin on public.soumissions;
create trigger soumissions_colonnes_admin before insert on public.soumissions
  for each row execute function public.soumissions_colonnes_admin();


-- ── 3. Suivi public : plus de notes internes ──
-- Les numéros de suivi se devinent (GKX-1042, GKX-1043…). Le suivi sans compte ne renvoie
-- donc plus que les statuts et les dates. Le client connecté voit toujours les notes de SES colis.
create or replace function public.suivre_livraison(p_numero text)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'numero_suivi', l.numero_suivi,
    'statut',       l.statut,
    'date_prevue',  l.date_prevue,
    'updated_at',   l.updated_at,
    'etapes', coalesce((
      select json_agg(json_build_object('statut', e.statut, 'created_at', e.created_at)
                      order by e.created_at)
      from public.livraison_etapes e where e.livraison_id = l.id), '[]'::json)
  )
  from public.livraisons l
  where upper(l.numero_suivi) = upper(trim(p_numero));
$$;
grant execute on function public.suivre_livraison(text) to anon, authenticated;


-- ── 4. Soumission expirée : date du jour à l'heure du Québec (et non UTC) ──
create or replace function public.repondre_soumission(p_id uuid, p_reponse text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_reponse in ('acceptee', 'refusee') then
    update public.soumissions set statut = p_reponse, repondue_at = now()
    where id = p_id and client_id = auth.uid() and statut = 'envoyee'
      and (valide_jusqu is null or valide_jusqu >= (now() at time zone 'America/Toronto')::date);
  elsif p_reponse = 'annulee' then
    update public.soumissions set statut = 'annulee', repondue_at = now()
    where id = p_id and client_id = auth.uid() and statut = 'demandee';
  else
    raise exception 'Réponse invalide';
  end if;
  if not found then
    raise exception 'Soumission introuvable, déjà traitée ou expirée';
  end if;
end $$;
revoke all on function public.repondre_soumission(uuid, text) from public, anon;
grant execute on function public.repondre_soumission(uuid, text) to authenticated;


-- ── 5. Réservation déjà payée : le client ne peut plus l'annuler lui-même ──
-- Sinon il pouvait payer par le lien Square puis annuler, et GK Groupe devait rembourser à la main.
-- p_raison (facultative) : une des valeurs permises par reservations_annulation_raison_check.
drop function if exists public.annuler_reservation(uuid);
create or replace function public.annuler_reservation(p_id uuid, p_raison text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.reservations set statut = 'annulee', annulation_raison = nullif(p_raison, '')
  where id = p_id and client_id = auth.uid() and statut = 'en_attente'
    and paiement_statut is distinct from 'payee'
    and paiement_url is null;  -- lien de paiement envoyé : il reste actif chez Square, donc pas d'annulation en ligne
  if not found then
    raise exception 'Réservation introuvable, déjà traitée ou lien de paiement envoyé (appelez-nous au 581-447-0086)';
  end if;
end $$;
revoke all on function public.annuler_reservation(uuid, text) from public, anon;
grant execute on function public.annuler_reservation(uuid, text) to authenticated;
