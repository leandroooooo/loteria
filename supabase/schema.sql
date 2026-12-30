-- Bolão da Sorte: esquema inicial do Supabase
-- Execute este arquivo no SQL Editor do projeto Supabase.

create extension if not exists pgcrypto;
create extension if not exists unaccent;

create table if not exists public.votes (
  id uuid primary key default gen_random_uuid(),
  participant_name text not null,
  normalized_name text not null unique,
  created_at timestamptz not null default now(),
  constraint participant_name_length check (char_length(trim(participant_name)) between 2 and 60)
);

create table if not exists public.vote_numbers (
  vote_id uuid not null references public.votes(id) on delete cascade,
  number integer not null check (number between 1 and 60),
  primary key (vote_id, number)
);

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.tie_decisions (
  id uuid primary key default gen_random_uuid(),
  selected_numbers integer[] not null,
  decided_by uuid not null references auth.users(id),
  decided_at timestamptz not null default now()
);

alter table public.votes enable row level security;
alter table public.vote_numbers enable row level security;
alter table public.admin_users enable row level security;
alter table public.tie_decisions enable row level security;

revoke all on public.votes, public.vote_numbers, public.admin_users, public.tie_decisions from anon, authenticated;
grant usage on schema public to anon, authenticated;

create or replace function public.submit_vote(p_name text, p_numbers integer[])
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_normalized text;
  v_id uuid;
  v_number integer;
begin
  if char_length(v_name) < 2 or char_length(v_name) > 60 then
    raise exception 'Informe um nome entre 2 e 60 caracteres.';
  end if;
  if p_numbers is null or cardinality(p_numbers) <> 9 then
    raise exception 'Escolha exatamente 9 dezenas.';
  end if;
  if (select count(distinct n) from unnest(p_numbers) as n) <> 9
     or exists (select 1 from unnest(p_numbers) as n where n < 1 or n > 60) then
    raise exception 'As 9 dezenas devem ser distintas e estar entre 01 e 60.';
  end if;

  v_normalized := lower(regexp_replace(unaccent(v_name), '[[:space:]]+', ' ', 'g'));
  perform pg_advisory_xact_lock(hashtext('bolao_sorte_votes'));
  if (select count(*) from public.votes) >= 15 then
    raise exception 'A votação já atingiu o limite de 15 participantes.';
  end if;

  insert into public.votes(participant_name, normalized_name)
  values (v_name, v_normalized) returning id into v_id;

  foreach v_number in array p_numbers loop
    insert into public.vote_numbers(vote_id, number) values (v_id, v_number);
  end loop;
  return jsonb_build_object('success', true, 'vote_id', v_id);
exception when unique_violation then
  raise exception 'Este nome já participou da votação.';
end;
$$;

-- Normalização sem acentos (ex.: João e Joao são tratados como o mesmo nome).

create or replace function public.public_results()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
  v_freq jsonb;
  v_cutoff integer;
  v_above integer[];
  v_tied integer[];
  v_final integer[];
  v_decision integer[];
  v_leaders integer;
begin
  select count(*) into v_count from public.votes;
  select coalesce(jsonb_agg(jsonb_build_object('number', n, 'votes', c) order by n), '[]'::jsonb)
    into v_freq
    from (select s.n, count(vn.number)::integer c
          from generate_series(1,60) s(n)
          left join public.vote_numbers vn on vn.number=s.n
          group by s.n) q;

  select count(*) into v_leaders
    from (select number from public.vote_numbers group by number
          having count(*) = (select coalesce(max(x.c),0) from
            (select count(*) c from public.vote_numbers group by number) x)) leaders;

  if v_count = 15 then
    select min(c) into v_cutoff from
      (select count(*) c from public.vote_numbers group by number order by c desc limit 9) top9;
    select coalesce(array_agg(n order by n), '{}'::integer[]) into v_above
      from (select number n from public.vote_numbers group by number having count(*) > v_cutoff) a;
    select coalesce(array_agg(n order by n), '{}'::integer[]) into v_tied
      from (select number n from public.vote_numbers group by number having count(*) = v_cutoff) t;
    select selected_numbers into v_decision from public.tie_decisions order by decided_at desc limit 1;

    if cardinality(v_above) + cardinality(v_tied) = 9 then
      select coalesce(array_agg(n order by n), '{}'::integer[]) into v_final
        from (select number n from public.vote_numbers group by number order by count(*) desc, number limit 9) z;
    elsif v_decision is not null then
      v_final := v_decision;
    end if;
  end if;

  return jsonb_build_object(
    'vote_count', v_count,
    'frequencies', v_freq,
    'leader_count', v_leaders,
    'tie_pending', (v_count = 15 and v_final is null and cardinality(v_tied) > 0),
    'tie_candidates', coalesce(to_jsonb(v_tied), '[]'::jsonb),
    'above_cutoff', coalesce(to_jsonb(v_above), '[]'::jsonb),
    'final_numbers', to_jsonb(v_final)
  );
end;
$$;

create or replace function public.resolve_cutoff_tie(p_selected_numbers integer[])
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_cutoff integer;
  v_above integer[];
  v_tied integer[];
begin
  if auth.uid() is null or not exists (select 1 from public.admin_users where user_id = auth.uid()) then
    raise exception 'Apenas administrador autorizado pode registrar o desempate.';
  end if;
  if (select count(*) from public.votes) <> 15 then
    raise exception 'A votação precisa ter 15 participantes.';
  end if;
  if p_selected_numbers is null or cardinality(p_selected_numbers) <> 9
     or (select count(distinct n) from unnest(p_selected_numbers) as n) <> 9 then
    raise exception 'Informe exatamente 9 dezenas distintas.';
  end if;
  select min(c) into v_cutoff from
    (select count(*) c from public.vote_numbers group by number order by c desc limit 9) top9;
  select coalesce(array_agg(number order by number), '{}'::integer[]) into v_above
    from (select number from public.vote_numbers group by number having count(*) > v_cutoff) a;
  select coalesce(array_agg(number order by number), '{}'::integer[]) into v_tied
    from (select number from public.vote_numbers group by number having count(*) = v_cutoff) t;
  if not (v_above <@ p_selected_numbers)
     or not (p_selected_numbers <@ (v_above || v_tied))
     or cardinality(p_selected_numbers) <> 9 then
    raise exception 'A seleção precisa conter todas as dezenas acima do corte e completar com dezenas empatadas.';
  end if;
  insert into public.tie_decisions(selected_numbers, decided_by)
  values (p_selected_numbers, auth.uid());
  return jsonb_build_object('success', true, 'selected_numbers', p_selected_numbers);
end;
$$;

revoke all on function public.submit_vote(text, integer[]) from public;
revoke all on function public.public_results() from public;
revoke all on function public.resolve_cutoff_tie(integer[]) from public;
grant execute on function public.submit_vote(text, integer[]) to anon, authenticated;
grant execute on function public.public_results() to anon, authenticated;
grant execute on function public.resolve_cutoff_tie(integer[]) to authenticated;
