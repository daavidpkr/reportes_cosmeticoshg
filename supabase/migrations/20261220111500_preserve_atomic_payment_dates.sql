begin;

-- Payment RPCs provide the canonical date array.  Preserve that explicit
-- value on in-place edits; only fall back to the old date for legacy callers
-- that omit it, and use today's date only for genuinely new payments.
create or replace function public.sync_report_payment_dates()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  old_count integer := case when tg_op = 'INSERT' then 0
    else jsonb_array_length(coalesce(old.abonos, '[]'::jsonb)) end;
  new_count integer := jsonb_array_length(coalesce(new.abonos, '[]'::jsonb));
  result jsonb := '[]'::jsonb;
  used_old integer[] := '{}'::integer[];
  i integer;
  j integer;
  matched integer;
  old_dates jsonb := case when tg_op = 'INSERT' then '[]'::jsonb
    else coalesce(old.fechas_abonos, '[]'::jsonb) end;
  supplied_date jsonb;
begin
  if new_count = 0 then
    new.fechas_abonos := '[]'::jsonb;
    return new;
  end if;

  for i in 0..new_count - 1 loop
    matched := null;
    if old_count > 0 then
      for j in 0..old_count - 1 loop
        if not (j = any(used_old))
           and old.abonos->j is not distinct from new.abonos->i
           and old.numeros_recibo[j + 1] is not distinct from new.numeros_recibo[i + 1]
           and coalesce(old.comentarios_abonos->j, '')
             is not distinct from coalesce(new.comentarios_abonos->i, '') then
          matched := j;
          exit;
        end if;
      end loop;
    end if;
    if matched is null and i < old_count and new_count = old_count then
      matched := i;
    end if;

    supplied_date := new.fechas_abonos->i;
    if supplied_date is not null then
      result := result || jsonb_build_array(supplied_date);
    elsif matched is not null then
      used_old := array_append(used_old, matched);
      result := result || jsonb_build_array(old_dates->matched);
    else
      result := result || jsonb_build_array(to_char(
        timezone('America/Guayaquil', statement_timestamp())::date,
        'YYYY-MM-DD'
      ));
    end if;
  end loop;
  new.fechas_abonos := result;
  return new;
end;
$$;

notify pgrst, 'reload schema';
commit;
