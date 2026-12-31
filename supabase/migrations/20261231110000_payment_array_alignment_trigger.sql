begin;

-- Legacy clients still call RPCs that update abonos before the cheque-date
-- projection. Normalize only the newly required ordinals with NULL so the
-- existing cardinality constraint remains enabled and historical metadata is
-- never fabricated.
create or replace function public.normalize_report_payment_date_arrays()
returns trigger
language plpgsql
set search_path = '' as $$
declare
  n integer;
  dates jsonb;
begin
  if new.fechas_cheque_abonos is null then
    return new;
  end if;
  n := jsonb_array_length(coalesce(new.abonos, '[]'::jsonb));
  dates := new.fechas_cheque_abonos;
  new.fechas_cheque_abonos := (
    select coalesce(jsonb_agg(coalesce(dates -> (i - 1), 'null'::jsonb)
                              order by i), '[]'::jsonb)
    from generate_series(1, n) positions(i)
  );
  return new;
end; $$;

drop trigger if exists report_payment_date_alignment on public.reportes_ventas;
create trigger report_payment_date_alignment
before insert or update of abonos, fechas_cheque_abonos
on public.reportes_ventas
for each row execute function public.normalize_report_payment_date_arrays();

notify pgrst, 'reload schema';
commit;
