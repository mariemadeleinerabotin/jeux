-- Scores anonymes de Trait d'union : une ligne par jour et par appareil
create table if not exists public.scores (
  jour date not null,
  joueur uuid not null,
  score integer not null check (score between 0 and 5000),
  cree timestamptz not null default now(),
  primary key (jour, joueur)
);
alter table public.scores enable row level security;
revoke all on public.scores from anon, authenticated;

-- Seule porte d'entrée : enregistre le premier score du jour et renvoie la place
create or replace function public.classer(p_jour date, p_joueur uuid, p_score integer)
returns json language plpgsql security definer set search_path = '' as $$
declare moi integer; r json;
begin
  if p_joueur is null or p_score is null or p_score not between 0 and 5000
     or p_jour is null or abs(p_jour - (now() at time zone 'Europe/Paris')::date) > 1 then
    raise exception 'score refuse';
  end if;
  insert into public.scores (jour, joueur, score) values (p_jour, p_joueur, p_score)
    on conflict (jour, joueur) do nothing;
  select s.score into moi from public.scores s where s.jour = p_jour and s.joueur = p_joueur;
  select json_build_object(
    'total', count(*),
    'place', 1 + count(*) filter (where s.score > moi),
    'score', moi,
    'tranches', (select json_agg(n order by t) from (
        select t, (select count(*) from public.scores x where x.jour = p_jour and least(9, x.score / 500) = t) n
        from generate_series(0, 9) t) h)
  ) into r from public.scores s where s.jour = p_jour;
  return r;
end $$;
revoke all on function public.classer(date, uuid, integer) from public;
grant execute on function public.classer(date, uuid, integer) to anon;
