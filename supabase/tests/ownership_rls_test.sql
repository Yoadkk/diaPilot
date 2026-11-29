begin;
select plan(41);

select has_table('public', 'profiles', 'profiles exists');
select has_table('public', 'medications', 'medications exists');
select has_table('public', 'pens', 'pens exists');
select has_table('public', 'dose_logs', 'dose_logs exists');
select row_security_active('public', 'profiles', 'profiles RLS is active');
select row_security_active('public', 'medications', 'medications RLS is active');
select row_security_active('public', 'pens', 'pens RLS is active');
select row_security_active('public', 'dose_logs', 'dose logs RLS is active');

select ok(not has_table_privilege('anon', 'public.profiles', 'select,insert,update,delete'), 'anon has no profile access');
select ok(not has_table_privilege('anon', 'public.medications', 'select,insert,update,delete'), 'anon has no medication access');
select ok(not has_table_privilege('anon', 'public.pens', 'select,insert,update,delete'), 'anon has no pen access');
select ok(not has_table_privilege('anon', 'public.dose_logs', 'select,insert,update,delete'), 'anon has no dose log access');
select ok(has_table_privilege('authenticated', 'public.profiles', 'select,insert,update'), 'authenticated has scoped profile grants');
select ok(has_table_privilege('authenticated', 'public.medications', 'select,insert,update,delete'), 'authenticated has medication CRUD grants');
select ok(has_table_privilege('authenticated', 'public.pens', 'select,insert,update,delete'), 'authenticated has pen CRUD grants');
select ok(has_table_privilege('authenticated', 'public.dose_logs', 'select,insert,update,delete'), 'authenticated has dose log CRUD grants');

insert into auth.users (id, email)
values
  ('11111111-1111-1111-1111-111111111111', 'owner-a@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'owner-b@example.test');

insert into public.profiles (id, display_name)
values
  ('11111111-1111-1111-1111-111111111111', 'Owner A'),
  ('22222222-2222-2222-2222-222222222222', 'Owner B');

insert into public.medications (id, user_id, name, usage_type, default_dose, dose_unit)
values
  ('aaaaaaaa-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'Owner A Medication', 'as_needed', 1, 'units'),
  ('bbbbbbbb-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'Owner B Medication', 'as_needed', 1, 'units');

insert into public.pens (id, user_id, medication_id, medication_name, opened_at, default_dose, dose_unit, usage_type, lifecycle_state)
values
  ('aaaaaaaa-aaaa-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'aaaaaaaa-1111-1111-1111-111111111111', 'Owner A Medication', current_date, 1, 'units', 'as_needed', 'active'),
  ('bbbbbbbb-bbbb-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'bbbbbbbb-2222-2222-2222-222222222222', 'Owner B Medication', current_date, 1, 'units', 'as_needed', 'active');

insert into public.dose_logs (id, user_id, medication_id, medication_name, pen_id, logged_at, dose_amount, dose_unit)
values
  ('aaaaaaaa-aaaa-aaaa-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'aaaaaaaa-1111-1111-1111-111111111111', 'Owner A Medication', 'aaaaaaaa-aaaa-1111-1111-111111111111', now(), 1, 'units'),
  ('bbbbbbbb-bbbb-bbbb-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'bbbbbbbb-2222-2222-2222-222222222222', 'Owner B Medication', 'bbbbbbbb-bbbb-2222-2222-2222-222222222222', now(), 1, 'units');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

select results_eq(
  $$select display_name from public.profiles order by display_name$$,
  array['Owner A'],
  'owner reads only their profile'
);
select results_eq(
  $$select name from public.medications order by name$$,
  array['Owner A Medication'],
  'owner reads only their medication'
);
select results_eq(
  $$select id from public.pens order by id$$,
  array['aaaaaaaa-aaaa-1111-1111-111111111111'::uuid],
  'owner reads only their pen'
);
select results_eq(
  $$select id from public.dose_logs order by id$$,
  array['aaaaaaaa-aaaa-aaaa-1111-111111111111'::uuid],
  'owner reads only their dose log'
);
select throws_ok(
  $$update public.medications set user_id = '22222222-2222-2222-2222-222222222222' where id = 'aaaaaaaa-1111-1111-1111-111111111111'$$,
  '42501',
  null,
  'owner cannot transfer a row to another user'
);
select throws_ok(
  $$insert into public.medications (id, user_id, name, usage_type, default_dose, dose_unit) values ('cccccccc-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'Invalid', 'other', 1, 'units')$$,
  '42501',
  null,
  'owner cannot insert a medication for another user'
);
select results_eq(
  $$update public.profiles set display_name = 'Compromised' where id = '22222222-2222-2222-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot update another user profile'
);
select throws_ok(
  $$insert into public.profiles (id, display_name) values ('22222222-2222-2222-2222-222222222222', 'Claimed') on conflict (id) do update set display_name = excluded.display_name$$,
  '42501',
  null,
  'owner cannot upsert another user profile'
);
select results_eq(
  $$update public.medications set name = 'Compromised' where id = 'bbbbbbbb-2222-2222-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot update another user medication'
);
select results_eq(
  $$update public.pens set medication_name = 'Compromised' where id = 'bbbbbbbb-bbbb-2222-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot update another user pen'
);
select results_eq(
  $$update public.dose_logs set notes = 'Compromised' where id = 'bbbbbbbb-bbbb-bbbb-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot update another user dose log'
);
select results_eq(
  $$delete from public.pens where id = 'bbbbbbbb-bbbb-2222-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot delete another user pen'
);
select results_eq(
  $$delete from public.dose_logs where id = 'bbbbbbbb-bbbb-bbbb-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot delete another user dose log'
);
select throws_ok(
  $$insert into public.pens (id, user_id, medication_id, medication_name, opened_at, default_dose, dose_unit, usage_type, lifecycle_state) values ('cccccccc-cccc-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'bbbbbbbb-2222-2222-2222-222222222222', 'Claimed', current_date, 1, 'units', 'as_needed', 'active')$$,
  '42501',
  null,
  'owner cannot insert a pen for another user'
);
select throws_ok(
  $$insert into public.dose_logs (id, user_id, medication_id, medication_name, logged_at, dose_amount, dose_unit) values ('cccccccc-cccc-cccc-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'bbbbbbbb-2222-2222-2222-222222222222', 'Claimed', now(), 1, 'units')$$,
  '42501',
  null,
  'owner cannot insert a dose log for another user'
);
select throws_ok(
  $$update public.pens set user_id = '22222222-2222-2222-2222-222222222222' where id = 'aaaaaaaa-aaaa-1111-1111-111111111111'$$,
  '42501',
  null,
  'owner cannot transfer a pen to another user'
);
select throws_ok(
  $$update public.dose_logs set user_id = '22222222-2222-2222-2222-222222222222' where id = 'aaaaaaaa-aaaa-aaaa-1111-111111111111'$$,
  '42501',
  null,
  'owner cannot transfer a dose log to another user'
);
select throws_ok(
  $$insert into public.pens (id, user_id, medication_id, medication_name, opened_at, default_dose, dose_unit, usage_type, lifecycle_state) values ('eeeeeeee-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111', 'aaaaaaaa-1111-1111-1111-111111111111', 'Owner A Medication', current_date, 1, 'units', 'as_needed', 'expired')$$,
  '23514',
  null,
  'expired is rejected as a persisted lifecycle value'
);
select lives_ok(
  $$insert into public.medications (id, user_id, name, usage_type, delivery_method, default_dose, dose_unit, schedule_frequency, scheduled_minutes_of_day) values ('eeeeeeee-6666-6666-6666-666666666666', '11111111-1111-1111-1111-111111111111', 'Owner A Oral', 'scheduled', 'oral', 500, 'mg', 'daily', array[480, 1200]::smallint[])$$,
  'oral medication supports multiple scheduled times without a pen'
);
select throws_ok(
  $$insert into public.medications (id, user_id, name, usage_type, delivery_method, default_dose, dose_unit, schedule_frequency, scheduled_minutes_of_day) values ('eeeeeeee-7777-7777-7777-777777777777', '11111111-1111-1111-1111-111111111111', 'Invalid Schedule', 'scheduled', 'oral', 1, 'mg', 'daily', array[1500]::smallint[])$$,
  '23514',
  null,
  'scheduled times outside the local-day range are rejected'
);
select throws_ok(
  $$insert into public.medications (id, user_id, name, usage_type, delivery_method, default_dose, dose_unit, schedule_frequency, scheduled_minutes_of_day) values ('eeeeeeee-8888-8888-8888-888888888888', '11111111-1111-1111-1111-111111111111', 'Invalid As Needed Schedule', 'as_needed', 'pen', 1, 'units', 'daily', array[480]::smallint[])$$,
  '23514',
  null,
  'as-needed medication cannot acquire an expected schedule'
);
select lives_ok(
  $$insert into public.medications (id, user_id, name, usage_type, default_dose, dose_unit) values ('dddddddd-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'Owner A Second', 'other', 1, 'units')$$,
  'owner can insert their medication'
);
select lives_ok(
  $$update public.medications set name = 'Owner A Updated' where id = 'aaaaaaaa-1111-1111-1111-111111111111'$$,
  'owner can update their medication'
);
select lives_ok(
  $$delete from public.medications where id = 'dddddddd-4444-4444-4444-444444444444'$$,
  'owner can delete their medication'
);
select results_eq(
  $$delete from public.medications where id = 'bbbbbbbb-2222-2222-2222-222222222222' returning id$$,
  array[]::uuid[],
  'owner cannot delete another user medication'
);

select * from finish();
rollback;
