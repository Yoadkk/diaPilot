create index dose_logs_user_pen_idx
  on public.dose_logs (user_id, pen_id)
  where pen_id is not null;
