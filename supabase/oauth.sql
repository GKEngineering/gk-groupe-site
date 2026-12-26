-- ============================================================
--  Connexion Google (et Apple plus tard) : nom du profil
--  Google fournit le nom dans full_name / name, pas dans nom_complet.
--  Le téléphone n'est jamais fourni : l'espace client le demande
--  à la première connexion (vue « Compléter votre profil »).
--  À lancer dans Supabase > SQL Editor. Relançable sans danger.
-- ============================================================

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, nom_complet, telephone)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'nom_complet',
             new.raw_user_meta_data->>'full_name',
             new.raw_user_meta_data->>'name'),
    new.raw_user_meta_data->>'telephone'
  )
  on conflict (id) do nothing;
  return new;
end $$;

-- ── Colonnes réservées : un client ne peut changer ni son email de profil ni is_admin ──
-- (l'email sert aux liens de l'admin et au lien de paiement Square ; il reste celui du compte)
create or replace function public.profiles_colonnes_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() or coalesce(auth.role(), '') = 'service_role' then return new; end if;
  new.email    := old.email;
  new.is_admin := old.is_admin;
  return new;
end $$;

drop trigger if exists profiles_colonnes_admin on public.profiles;
create trigger profiles_colonnes_admin
  before update on public.profiles
  for each row execute function public.profiles_colonnes_admin();
