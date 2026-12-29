begin;

-- Bank identifiers are deliberately independent from visible labels/assets.
alter table public.reportes_ventas
  add column if not exists bancos_emisores_abonos text[];

alter table public.reportes_ventas
  drop constraint if exists reportes_ventas_payment_banks_check;
alter table public.reportes_ventas
  add constraint reportes_ventas_payment_banks_check check (
    bancos_emisores_abonos is null or (
      cardinality(bancos_emisores_abonos) = jsonb_array_length(coalesce(abonos, '[]'::jsonb))
      and array_remove(bancos_emisores_abonos, null::text) <@
          array['internacional','austro','pichincha','pacifico','produbanco']::text[]
    )
  );

-- Normalizes every payment metadata vector before a canonical RPC update.
-- Oversized vectors are rejected; shorter vectors are padded positionally.
create or replace function public.normalize_report_payment_metadata()
returns trigger language plpgsql set search_path = '' as $$
declare
  n integer := jsonb_array_length(coalesce(new.abonos, '[]'::jsonb));
  pos integer;
  method text;
  bank text;
begin
  if jsonb_typeof(coalesce(new.abonos, '[]'::jsonb)) <> 'array' then
    raise exception 'payment_metadata_alignment';
  end if;
  if jsonb_typeof(coalesce(new.comentarios_abonos, '[]'::jsonb)) <> 'array'
     or jsonb_array_length(coalesce(new.comentarios_abonos, '[]'::jsonb)) > n
     or jsonb_typeof(coalesce(new.fechas_abonos, '[]'::jsonb)) <> 'array'
     or jsonb_array_length(coalesce(new.fechas_abonos, '[]'::jsonb)) > n
     or cardinality(coalesce(new.numeros_recibo, '{}'::bigint[])) > n
     or cardinality(coalesce(new.metodos_pago_abonos, '{}'::text[])) > n
     or cardinality(coalesce(new.numeros_cheque_abonos, '{}'::text[])) > n
     or (cardinality(coalesce(new.bancos_emisores_abonos, '{}'::text[])) > n
       and not (
         tg_op = 'UPDATE'
         and new.bancos_emisores_abonos is not distinct from old.bancos_emisores_abonos
         and jsonb_array_length(coalesce(new.abonos, '[]'::jsonb)) <
             jsonb_array_length(coalesce(old.abonos, '[]'::jsonb))
       )) then
    raise exception 'payment_metadata_alignment';
  end if;

  new.comentarios_abonos := coalesce((select jsonb_agg(
    coalesce(new.comentarios_abonos -> (position_index - 1), 'null'::jsonb)
      order by position_index)
     from generate_series(1, n) as positions(position_index)), '[]'::jsonb);
  new.fechas_abonos := coalesce((select jsonb_agg(
    coalesce(new.fechas_abonos -> (position_index - 1), 'null'::jsonb)
      order by position_index)
    from generate_series(1, n) as positions(position_index)), '[]'::jsonb);
  new.numeros_recibo := coalesce(array(
    select new.numeros_recibo[position_index]
    from generate_series(1, n) as positions(position_index)
    order by position_index), '{}'::bigint[]);
  new.metodos_pago_abonos := coalesce(array(
    select new.metodos_pago_abonos[position_index]
    from generate_series(1, n) as positions(position_index)
    order by position_index), array_fill(null::text, array[0]));
  new.numeros_cheque_abonos := coalesce(array(
    select new.numeros_cheque_abonos[position_index]
    from generate_series(1, n) as positions(position_index)
    order by position_index), array_fill(null::text, array[0]));
  new.bancos_emisores_abonos := case when new.bancos_emisores_abonos is null
    then null else coalesce(array(
      select new.bancos_emisores_abonos[position_index]
      from generate_series(1, n) as positions(position_index)
      order by position_index), array_fill(null::text, array[0])) end;

  for pos in 1..n loop
    method := new.metodos_pago_abonos[pos];
    bank := new.bancos_emisores_abonos[pos];
    if method is not null and method not in ('transferencia','efectivo','cheque') then
      raise exception 'invalid_payment_method';
    end if;
    if method is not null and method <> 'cheque' and bank is not null then
      raise exception 'invalid_payment_bank_method';
    end if;
    if bank is not null and bank not in ('internacional','austro','pichincha','pacifico','produbanco') then
      raise exception 'invalid_payment_bank';
    end if;
    if method <> 'cheque' and new.numeros_cheque_abonos[pos] is not null then
      raise exception 'invalid_check_number';
    end if;
  end loop;
  return new;
end; $$;

drop trigger if exists normalize_report_payment_metadata on public.reportes_ventas;
create trigger normalize_report_payment_metadata
before insert or update of abonos, comentarios_abonos, fechas_abonos,
  numeros_recibo, metodos_pago_abonos, numeros_cheque_abonos,
  bancos_emisores_abonos on public.reportes_ventas
for each row execute function public.normalize_report_payment_metadata();

notify pgrst, 'reload schema';

commit;
