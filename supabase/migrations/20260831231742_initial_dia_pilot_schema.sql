create table public.medications (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  usage_type text not null check (usage_type in ('scheduled', 'as_needed', 'other')),
  delivery_method text not null default 'pen' check (delivery_method in ('pen', 'injection', 'oral', 'inhaled', 'pump', 'other')),
  default_dose double precision not null check (default_dose > 0),
  dose_unit text not null check (length(trim(dose_unit)) > 0),
  schedule_frequency text check (schedule_frequency in ('daily', 'weekly')),
  scheduled_minutes_of_day smallint[],
  schedule_weekday smallint check (schedule_weekday between 1 and 7),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, id),
  check (
    (
      schedule_frequency is null
      and scheduled_minutes_of_day is null
      and schedule_weekday is null
    )
    or (
      schedule_frequency is not null
      and scheduled_minutes_of_day is not null
      and cardinality(scheduled_minutes_of_day) > 0
      and 0 <= all(scheduled_minutes_of_day)
      and 1439 >= all(scheduled_minutes_of_day)
      and (
        (schedule_frequency = 'daily' and schedule_weekday is null)
        or (schedule_frequency = 'weekly' and schedule_weekday is not null)
      )
    )
  ),
  check (usage_type <> 'as_needed' or schedule_frequency is null)
);

create table public.pens (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  medication_id uuid not null,
  medication_name text not null check (length(trim(medication_name)) > 0),
  opened_at date not null,
  printed_expiration_date date,
  after_opening_lifetime_days integer check (after_opening_lifetime_days >= 0),
  default_dose double precision not null check (default_dose > 0),
  dose_unit text not null check (length(trim(dose_unit)) > 0),
  schedule_frequency text check (schedule_frequency in ('daily', 'weekly')),
  scheduled_minutes_of_day smallint[],
  schedule_weekday smallint check (schedule_weekday between 1 and 7),
  usage_type text not null check (usage_type in ('scheduled', 'as_needed', 'other')),
  lifecycle_state text not null check (lifecycle_state in ('active', 'finished', 'archived')),
  ended_at timestamptz,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, id),
  foreign key (user_id, medication_id)
    references public.medications(user_id, id)
    on delete cascade,
  check (
    (
      schedule_frequency is null
      and scheduled_minutes_of_day is null
      and schedule_weekday is null
    )
    or (
      schedule_frequency is not null
      and scheduled_minutes_of_day is not null
      and cardinality(scheduled_minutes_of_day) > 0
      and 0 <= all(scheduled_minutes_of_day)
      and 1439 >= all(scheduled_minutes_of_day)
      and (
        (schedule_frequency = 'daily' and schedule_weekday is null)
        or (schedule_frequency = 'weekly' and schedule_weekday is not null)
      )
    )
  ),
  check (usage_type <> 'as_needed' or schedule_frequency is null),
  check ((lifecycle_state = 'archived') = (archived_at is not null))
);

create table public.dose_logs (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  medication_id uuid not null,
  medication_name text not null check (length(trim(medication_name)) > 0),
  pen_id uuid,
  logged_at timestamptz not null,
  dose_amount double precision not null check (dose_amount > 0),
  dose_unit text not null check (length(trim(dose_unit)) > 0),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  foreign key (user_id, medication_id)
    references public.medications(user_id, id)
    on delete cascade,
  foreign key (user_id, pen_id)
    references public.pens(user_id, id)
    on delete set null (pen_id)
);

create index medications_user_updated_idx
  on public.medications (user_id, updated_at);
create index pens_user_updated_idx
  on public.pens (user_id, updated_at);
create index pens_user_medication_idx
  on public.pens (user_id, medication_id);
create index dose_logs_user_updated_idx
  on public.dose_logs (user_id, updated_at);
create index dose_logs_user_medication_logged_idx
  on public.dose_logs (user_id, medication_id, logged_at desc);

alter table public.medications enable row level security;
alter table public.pens enable row level security;
alter table public.dose_logs enable row level security;

revoke all on table public.medications from anon, authenticated;
revoke all on table public.pens from anon, authenticated;
revoke all on table public.dose_logs from anon, authenticated;

grant select, insert, update, delete on table public.medications to authenticated;
grant select, insert, update, delete on table public.pens to authenticated;
grant select, insert, update, delete on table public.dose_logs to authenticated;

create policy "Users select their own medications"
on public.medications for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users insert their own medications"
on public.medications for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users update their own medications"
on public.medications for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users delete their own medications"
on public.medications for delete
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users select their own pens"
on public.pens for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users insert their own pens"
on public.pens for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users update their own pens"
on public.pens for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users delete their own pens"
on public.pens for delete
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users select their own dose logs"
on public.dose_logs for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users insert their own dose logs"
on public.dose_logs for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users update their own dose logs"
on public.dose_logs for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users delete their own dose logs"
on public.dose_logs for delete
to authenticated
using ((select auth.uid()) = user_id);
