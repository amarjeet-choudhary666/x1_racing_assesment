-- Part 2: allow members to reserve checked-out books and record when a
-- reservation becomes available.

create table if not exists public.reservations (
  id          uuid primary key default gen_random_uuid(),
  member_id   uuid not null references public.members(id) on delete cascade,
  book_id     uuid not null references public.books(id) on delete cascade,
  status      text not null default 'pending'
              check (status in ('pending', 'notified', 'fulfilled', 'cancelled')),
  created_at  timestamptz not null default now(),
  notified_at timestamptz,
  closed_at   timestamptz
);

create unique index if not exists reservations_one_open_per_member_book
  on public.reservations (member_id, book_id)
  where status in ('pending', 'notified');

create index if not exists reservations_book_status_created_at
  on public.reservations (book_id, status, created_at);

create or replace function public.ensure_book_is_checked_out_for_reservation()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.created_at := now();
  new.notified_at := null;
  new.closed_at := null;

  if new.status <> 'pending' then
    raise exception 'A new reservation must have pending status';
  end if;

  if not exists (
    select 1
      from public.loans
     where book_id = new.book_id
       and returned_on is null
  ) then
    raise exception 'A book can only be reserved while it is on loan';
  end if;

  return new;
end;
$$;

drop trigger if exists reservations_require_checked_out_book on public.reservations;
create trigger reservations_require_checked_out_book
before insert on public.reservations
for each row execute function public.ensure_book_is_checked_out_for_reservation();

create or replace function public.notify_next_reservation_on_return()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  next_reservation_id uuid;
begin
  if old.returned_on is null and new.returned_on is not null then
    update public.reservations
       set status = 'notified',
           notified_at = now()
     where id = (
       select id
         from public.reservations
        where book_id = new.book_id
          and status = 'pending'
        order by created_at, id
        limit 1
     )
    returning id into next_reservation_id;

    if next_reservation_id is not null then
      perform pg_notify(
        'reservation_updates',
        json_build_object(
          'reservation_id', next_reservation_id,
          'book_id', new.book_id
        )::text
      );
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists loans_notify_reservation_return on public.loans;
create trigger loans_notify_reservation_return
after update of returned_on on public.loans
for each row execute function public.notify_next_reservation_on_return();

alter table public.reservations enable row level security;

drop policy if exists members_own_row on public.members;
create policy members_own_row on public.members
  for select
  using (email = (select auth.jwt() ->> 'email'));

drop policy if exists loans_own_rows on public.loans;
create policy loans_own_rows on public.loans
  for select
  using (
    exists (
      select 1
        from public.members
       where members.id = loans.member_id
         and members.email = (select auth.jwt() ->> 'email')
    )
  );

drop policy if exists reservations_read_own on public.reservations;
create policy reservations_read_own on public.reservations
  for select
  using (
    exists (
      select 1
        from public.members
       where members.id = reservations.member_id
         and members.email = (select auth.jwt() ->> 'email')
    )
  );

drop policy if exists reservations_insert_own on public.reservations;
create policy reservations_insert_own on public.reservations
  for insert
  with check (
    status = 'pending'
    and exists (
      select 1
        from public.members
       where members.id = reservations.member_id
         and members.email = (select auth.jwt() ->> 'email')
    )
  );

grant select, insert on public.reservations to authenticated;

do $$
declare
  v_ok boolean;
begin
  select to_regclass('public.reservations') is not null into v_ok;
  raise notice '[1/3] reservations table created ......... %',
    case when v_ok then 'PASS' else 'FAIL' end;

  select exists (
    select 1
      from pg_indexes
     where schemaname = 'public'
       and indexname = 'reservations_one_open_per_member_book'
  ) into v_ok;
  raise notice '[2/3] duplicate open reservations blocked %',
    case when v_ok then 'PASS' else 'FAIL' end;

  select count(*) = 2 into v_ok
    from pg_trigger
   where not tgisinternal
     and tgname in (
       'reservations_require_checked_out_book',
       'loans_notify_reservation_return'
     );
  raise notice '[3/3] reservation validation/notification triggers %',
    case when v_ok then 'PASS' else 'FAIL' end;
end$$;
