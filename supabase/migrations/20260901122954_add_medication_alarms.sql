alter table public.medications
  add column if not exists alarm_enabled boolean not null default false,
  add column if not exists alarm_frequency text,
  add column if not exists alarm_minute_of_day smallint,
  add column if not exists alarm_weekday smallint;

alter table public.medications
  add constraint medications_alarm_configuration_check
  check (
    (
      alarm_enabled = false
      and alarm_frequency is null
      and alarm_minute_of_day is null
      and alarm_weekday is null
    )
    or (
      alarm_frequency in ('daily', 'weekly')
      and alarm_minute_of_day between 0 and 1439
      and (
        (alarm_frequency = 'daily' and alarm_weekday is null)
        or (alarm_frequency = 'weekly' and alarm_weekday between 1 and 7)
      )
    )
  );

comment on column public.medications.alarm_enabled is
  'Whether the owner opted in to the separately configured medication alarm.';
comment on column public.medications.alarm_frequency is
  'Daily or weekly cadence for the medication alarm.';
comment on column public.medications.alarm_minute_of_day is
  'Owner-local alarm time expressed as minutes after midnight.';
comment on column public.medications.alarm_weekday is
  'Calendar weekday (1 Sunday through 7 Saturday) for weekly alarms.';
