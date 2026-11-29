-- The legacy "other" mode meant either an existing explicit routine or no
-- routine at all. Preserve both meanings while reducing the public model to
-- Planned (`scheduled`) and As Needed (`as_needed`).
alter table public.medications
  drop constraint if exists medications_usage_type_check;
alter table public.pens
  drop constraint if exists pens_usage_type_check;

update public.medications
set usage_type = case
  when schedule_frequency is not null then 'scheduled'
  else 'as_needed'
end,
reminder_enabled = case
  when schedule_frequency is not null then reminder_enabled
  else false
end,
alarm_enabled = case
  when schedule_frequency is not null then alarm_enabled
  else false
end,
alarm_frequency = case
  when schedule_frequency is not null then alarm_frequency
  else null
end,
alarm_minute_of_day = case
  when schedule_frequency is not null then alarm_minute_of_day
  else null
end,
alarm_weekday = case
  when schedule_frequency is not null then alarm_weekday
  else null
end
where usage_type = 'other';

-- Enforce the As Needed notification contract for both migrated and already
-- canonical rows before adding the new constraint.
update public.medications
set reminder_enabled = false,
    alarm_enabled = false,
    alarm_frequency = null,
    alarm_minute_of_day = null,
    alarm_weekday = null
where usage_type = 'as_needed';

update public.pens
set usage_type = case
  when schedule_frequency is not null then 'scheduled'
  else 'as_needed'
end
where usage_type = 'other';

alter table public.medications
  add constraint medications_usage_type_check
  check (usage_type in ('scheduled', 'as_needed'));
alter table public.pens
  add constraint pens_usage_type_check
  check (usage_type in ('scheduled', 'as_needed'));

alter table public.medications
  add constraint medications_as_needed_notifications_check
  check (
    usage_type <> 'as_needed'
    or (
      reminder_enabled = false
      and alarm_enabled = false
      and alarm_frequency is null
      and alarm_minute_of_day is null
      and alarm_weekday is null
    )
  );

comment on column public.medications.usage_type is
  'Tracking Mode: scheduled (Planned) or as_needed (As Needed).';
