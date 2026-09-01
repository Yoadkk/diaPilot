alter table public.medications
  add column if not exists reminder_enabled boolean not null default false;

comment on column public.medications.reminder_enabled is
  'User opt-in for owner-scoped local routine notifications.';
