-- Suivi anonyme : une ligne par jour, par jeu et par appareil
create table if not exists public.suivi (
  jour date not null,
  jeu text not null check (jeu in ('Avant / Après', 'Carrefour', 'Trait d''union')),
  joueur uuid not null,
  fini boolean not null default false,
  reussi boolean,
  valeur integer,
  primary key (jour, jeu, joueur)
);
alter table public.suivi enable row level security;
revoke all on public.suivi from anon, authenticated;

create or replace function public.noter(p_jour date, p_jeu text, p_joueur uuid, p_fini boolean, p_reussi boolean, p_valeur integer)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_joueur is null or p_jour is null or p_valeur not between 0 and 5000
     or abs(p_jour - (now() at time zone 'Europe/Paris')::date) > 1 then
    raise exception 'suivi refuse';
  end if;
  insert into public.suivi (jour, jeu, joueur, fini, reussi, valeur)
    values (p_jour, p_jeu, p_joueur, coalesce(p_fini, false), p_reussi, p_valeur)
  on conflict (jour, jeu, joueur) do update
    set fini = excluded.fini, reussi = excluded.reussi, valeur = excluded.valeur
    where not public.suivi.fini and excluded.fini;
end $$;
revoke all on function public.noter(date, text, uuid, boolean, boolean, integer) from public;
grant execute on function public.noter(date, text, uuid, boolean, boolean, integer) to anon;

-- Le tableau à consulter
create or replace view public.bilan with (security_invoker = on) as
  select jour, jeu, count(*) as commences, count(*) filter (where fini) as finis,
    case when jeu = 'Trait d''union' then null else count(*) filter (where reussi) end as reussis,
    case when jeu = 'Trait d''union' then round(avg(valeur) filter (where fini))
      else round(avg(valeur) filter (where reussi), 1) end as moyenne
  from public.suivi group by jour, jeu order by jour desc, jeu;
revoke all on public.bilan from anon, authenticated;
