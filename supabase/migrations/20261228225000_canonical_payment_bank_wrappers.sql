begin;

-- Keep the deployed financial contracts compatible while adding bank metadata
-- to the same RPC transaction. The legacy implementation is called inside the
-- wrapper transaction; bank metadata is then updated before the RPC returns.

alter function public.enterprise_upsert_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text)
rename to enterprise_upsert_report_payment_legacy;

create function public.enterprise_upsert_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_is_new boolean, p_expected_amount numeric,
  p_expected_receipt bigint, p_expected_comment text, p_expected_date date,
  p_expected_method text, p_expected_check_number text,
  p_new_amount numeric, p_new_receipt bigint, p_new_comment text,
  p_new_date date, p_new_method text, p_new_check_number text,
  p_expected_bank text default null, p_new_bank text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  old_banks text[];
  old_methods text[];
  payment_count integer;
  effective_bank text;
  banks text[];
  legacy_expected_method text;
  prior_result jsonb;
  request_fingerprint jsonb;
begin
  if p_request_id is null or p_new_method is null
     or p_new_method not in ('transferencia','efectivo','cheque') then
    raise exception 'invalid_payment_method';
  end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'upsert_report_payment', 'ref_fact', btrim(p_ref_fact),
    'row_number', p_row_number, 'report_name', btrim(p_report_name),
    'payment_index', p_payment_index, 'is_new', p_is_new,
    'expected_amount', p_expected_amount, 'expected_receipt', p_expected_receipt,
    'expected_comment', p_expected_comment, 'expected_date', p_expected_date,
    'expected_method', p_expected_method, 'expected_check_number', p_expected_check_number,
    'expected_bank', p_expected_bank, 'new_amount', p_new_amount,
    'new_receipt', p_new_receipt, 'new_comment', p_new_comment,
    'new_date', p_new_date, 'new_method', p_new_method,
    'new_check_number', p_new_check_number, 'new_bank', p_new_bank
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select result into prior_result from public.enterprise_requests
    where organization_id = org and request_id = p_request_id;
  if found and prior_result->'request_fingerprint' is distinct from request_fingerprint then
    raise exception 'request_id_reused';
  elsif found then
    return;
  end if;
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
      and action <> 'upsert_report_payment'
  ) then
    raise exception 'request_id_reused';
  end if;
  if p_new_method <> 'cheque' and p_new_bank is not null then
    raise exception 'invalid_payment_bank_method';
  end if;
  if p_new_bank is not null
     and nullif(btrim(p_new_bank), '') not in
       ('internacional','austro','pichincha','pacifico','produbanco') then
    raise exception 'invalid_payment_bank';
  end if;
  select metodos_pago_abonos, bancos_emisores_abonos
    into old_methods, old_banks
  from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name)
  for update;
  if not found then raise exception 'report_row_not_found'; end if;
  select jsonb_array_length(coalesce(abonos, '[]'::jsonb))
    into payment_count
  from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);
  old_methods := coalesce(old_methods, array_fill(null::text, array[payment_count]));
  while cardinality(old_methods) < payment_count loop
    old_methods := array_append(old_methods, null::text);
  end loop;
  if not p_is_new and
     (p_payment_index < 0 or p_payment_index >= payment_count) then
    raise exception 'payment_conflict';
  end if;
  legacy_expected_method := p_expected_method;
  if not p_is_new and old_methods[p_payment_index + 1] is distinct from p_expected_method then
    raise exception 'payment_conflict';
  end if;
  if not p_is_new and p_payment_index < payment_count
     and p_expected_bank is not null
     and old_banks[p_payment_index + 1] is distinct from p_expected_bank then
    raise exception 'payment_conflict';
  end if;
  if p_new_method = 'cheque' and p_is_new
     and nullif(btrim(coalesce(p_new_bank, '')), '') is null then
    raise exception 'invalid_payment_bank';
  end if;
  if p_new_method = 'cheque' and not p_is_new
     and p_payment_index < payment_count
     and old_methods[p_payment_index + 1] is distinct from 'cheque'
     and nullif(btrim(coalesce(p_new_bank, '')), '') is null then
    raise exception 'invalid_payment_bank';
  end if;

  -- CANDIDATO PARA PRUEBAS: no alterar el metodo previo ni su auditoria.
  -- Solo limpiar el banco al convertir un cheque a otro metodo.
  if not p_is_new and old_methods[p_payment_index + 1] = 'cheque'
     and p_new_method <> 'cheque' then
    banks := coalesce(old_banks, array_fill(null::text, array[payment_count]));
    while cardinality(banks) < payment_count loop
      banks := array_append(banks, null::text);
    end loop;
    banks[p_payment_index + 1] := null;
    update public.reportes_ventas
    set bancos_emisores_abonos = banks
    where organization_id = org and ref_fact = btrim(p_ref_fact)
      and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);
  end if;

  perform public.enterprise_upsert_report_payment_legacy(
    p_request_id,p_ref_fact,p_row_number,p_report_name,p_payment_index,
    p_is_new,p_expected_amount,p_expected_receipt,p_expected_comment,
    p_expected_date,legacy_expected_method,
    case when legacy_expected_method = 'cheque'
      then p_expected_check_number else null end,
    p_new_amount,
    p_new_receipt,p_new_comment,p_new_date,p_new_method,p_new_check_number);

  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object('request_fingerprint', request_fingerprint)
  where organization_id = org and request_id = p_request_id;
  if not found then
    insert into public.enterprise_requests(organization_id, request_id, action, result)
      values (org, p_request_id, 'upsert_report_payment',
        jsonb_build_object('request_fingerprint', request_fingerprint));
  end if;

  select jsonb_array_length(coalesce(abonos, '[]'::jsonb)), bancos_emisores_abonos
    into payment_count, old_banks
  from public.reportes_ventas
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name)
  for update;
  banks := coalesce(old_banks, array_fill(null::text, array[payment_count]));
  while cardinality(banks) < payment_count loop
    banks := array_append(banks, null::text);
  end loop;
  effective_bank := nullif(btrim(coalesce(p_new_bank, '')), '');
  if p_new_method = 'cheque' and effective_bank is null
     and not p_is_new and p_payment_index < cardinality(banks) then
    effective_bank := banks[p_payment_index + 1];
  end if;
  if p_payment_index < 0 or p_payment_index >= payment_count then
    raise exception 'payment_conflict';
  end if;
  banks[p_payment_index + 1] := case when p_new_method = 'cheque'
    then effective_bank else null end;
  update public.reportes_ventas set bancos_emisores_abonos = banks
  where organization_id = org and ref_fact = btrim(p_ref_fact)
    and nro_fila = p_row_number and mes_reporte = btrim(p_report_name);
  update public.report_payment_audit
  set details = coalesce(details, '{}'::jsonb) || jsonb_build_object('bank_id', effective_bank)
  where organization_id = org
    and details->>'request_id' = p_request_id::text;
end; $$;

alter function public.enterprise_delete_report_payment(
  uuid,text,integer,text,integer,numeric,bigint,text,date,text,text)
rename to enterprise_delete_report_payment_legacy;

create function public.enterprise_delete_report_payment(
  p_request_id uuid, p_ref_fact text, p_row_number integer, p_report_name text,
  p_payment_index integer, p_expected_amount numeric,
  p_expected_receipt bigint default null, p_expected_comment text default '',
  p_expected_date date default null, p_expected_method text default null,
  p_expected_check_number text default null, p_expected_bank text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  before_banks text[];
  n integer;
  after_banks text[];
  prior_result jsonb;
  request_fingerprint jsonb;
begin
  if p_request_id is null then raise exception 'invalid request id'; end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'delete_report_payment', 'ref_fact', btrim(p_ref_fact),
    'row_number', p_row_number, 'report_name', btrim(p_report_name),
    'payment_index', p_payment_index, 'expected_amount', p_expected_amount,
    'expected_receipt', p_expected_receipt, 'expected_comment', p_expected_comment,
    'expected_date', p_expected_date, 'expected_method', p_expected_method,
    'expected_check_number', p_expected_check_number, 'expected_bank', p_expected_bank
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select result into prior_result from public.enterprise_requests
    where organization_id = org and request_id = p_request_id;
  if found and prior_result->'request_fingerprint' is distinct from request_fingerprint then
    raise exception 'request_id_reused';
  elsif found then
    return;
  end if;
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
      and action <> 'delete_report_payment'
  ) then
    raise exception 'request_id_reused';
  end if;
  select bancos_emisores_abonos, jsonb_array_length(coalesce(abonos,'[]'::jsonb))
    into before_banks, n
  from public.reportes_ventas
  where organization_id=org and ref_fact=btrim(p_ref_fact)
    and nro_fila=p_row_number and mes_reporte=btrim(p_report_name)
  for update;
  if not found or p_payment_index < 0 or p_payment_index >= n then
    raise exception 'payment_conflict';
  end if;
  if p_expected_bank is not null and before_banks[p_payment_index + 1]
     is distinct from p_expected_bank then
    raise exception 'payment_conflict';
  end if;
  -- CANDIDATO PARA PRUEBAS: quitar temporalmente la proyeccion de bancos
  -- antes de que la RPC antigua desplace los metodos. before_banks conserva
  -- todos los valores; despues se escribe el vector sin el indice eliminado.
  -- Si falla la RPC antigua, la transaccion revierte ambos cambios.
  update public.reportes_ventas set bancos_emisores_abonos = null
  where organization_id=org and ref_fact=btrim(p_ref_fact)
    and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);

  perform public.enterprise_delete_report_payment_legacy(
    p_request_id,p_ref_fact,p_row_number,p_report_name,p_payment_index,
    p_expected_amount,p_expected_receipt,p_expected_comment,p_expected_date,
    p_expected_method,p_expected_check_number);

  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object('request_fingerprint', request_fingerprint)
  where organization_id = org and request_id = p_request_id;
  if not found then
    insert into public.enterprise_requests(organization_id, request_id, action, result)
      values (org, p_request_id, 'delete_report_payment',
        jsonb_build_object('request_fingerprint', request_fingerprint));
  end if;
  select coalesce(array_agg(value order by ordinality)
    filter (where ordinality <> p_payment_index + 1), '{}'::text[])
    into after_banks
  from unnest(coalesce(before_banks, array_fill(null::text, array[n])))
    with ordinality as x(value, ordinality);
  update public.reportes_ventas set bancos_emisores_abonos = after_banks
  where organization_id=org and ref_fact=btrim(p_ref_fact)
    and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);
end; $$;

alter function public.enterprise_save_report_row(
  uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb)
rename to enterprise_save_report_row_legacy;

create function public.enterprise_save_report_row(
  p_request_id uuid, p_row_number integer, p_report_name text, p_ref_fact text,
  p_cliente text, p_commercial_name text, p_invoice_date date, p_sale numeric,
  p_seller text, p_nail_polish numeric, p_payments jsonb,
  p_payment_receipts jsonb, p_payment_comments jsonb, p_invoice_number text,
  p_payment_methods jsonb, p_check_numbers jsonb,
  p_payment_banks jsonb default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  org uuid := public.require_current_organization_id();
  n integer := jsonb_array_length(coalesce(p_payments, '[]'::jsonb));
  banks text[];
  previous_banks text[];
  prior_result jsonb;
  request_fingerprint jsonb;
begin
  if p_request_id is null then raise exception 'invalid request id'; end if;
  request_fingerprint := jsonb_build_object(
    'operation', 'save_report_row', 'row_number', p_row_number,
    'report_name', btrim(p_report_name), 'ref_fact', btrim(p_ref_fact),
    'cliente', p_cliente, 'commercial_name', p_commercial_name,
    'invoice_date', p_invoice_date, 'sale', p_sale, 'seller', p_seller,
    'nail_polish', p_nail_polish, 'payments', p_payments,
    'payment_receipts', p_payment_receipts, 'payment_comments', p_payment_comments,
    'invoice_number', p_invoice_number, 'payment_methods', p_payment_methods,
    'check_numbers', p_check_numbers, 'payment_banks', p_payment_banks
  );
  perform pg_advisory_xact_lock(
    hashtextextended(org::text || ':' || p_request_id::text, 0)
  );
  select result into prior_result from public.enterprise_requests
    where organization_id = org and request_id = p_request_id;
  if found and prior_result->'request_fingerprint' is distinct from request_fingerprint then
    raise exception 'request_id_reused';
  elsif found then
    return;
  end if;
  if exists (
    select 1 from public.enterprise_requests
    where organization_id = org and request_id = p_request_id
      and action <> 'save_report_row'
  ) then
    raise exception 'request_id_reused';
  end if;
  if p_payment_banks is not null
     and (jsonb_typeof(p_payment_banks) <> 'array'
       or jsonb_array_length(p_payment_banks) <> n) then
    raise exception 'payment_metadata_alignment';
  end if;
  if p_payment_banks is not null and exists (
    select 1 from jsonb_array_elements(p_payment_banks) item
    where item is not null and jsonb_typeof(item) <> 'null'
      and (nullif(btrim(item #>> '{}'),'') is null
        or item #>> '{}' not in ('internacional','austro','pichincha','pacifico','produbanco'))
  ) then raise exception 'invalid_payment_bank'; end if;
  if p_payment_methods is not null
     and (jsonb_typeof(p_payment_methods) <> 'array'
       or jsonb_array_length(p_payment_methods) <> n) then
    raise exception 'payment_metadata_alignment';
  end if;
  if p_check_numbers is not null
     and (jsonb_typeof(p_check_numbers) <> 'array'
       or jsonb_array_length(p_check_numbers) <> n) then
    raise exception 'payment_metadata_alignment';
  end if;
  if p_payment_banks is not null and p_payment_methods is not null
     and exists (
       select 1
       from jsonb_array_elements(p_payment_methods) with ordinality as methods(item, ordinality)
       left join jsonb_array_elements(p_payment_banks) with ordinality as banks(item, ordinality)
         on banks.ordinality = methods.ordinality
       where nullif(btrim(coalesce(banks.item #>> '{}','')), '') is not null
         and methods.item #>> '{}' <> 'cheque'
     ) then
    raise exception 'invalid_payment_bank_method';
  end if;
  select bancos_emisores_abonos into previous_banks
  from public.reportes_ventas where organization_id=org
    and ref_fact=btrim(p_ref_fact) and nro_fila=p_row_number
    and mes_reporte=btrim(p_report_name) for update;
  perform public.enterprise_save_report_row_legacy(
    p_request_id,p_row_number,p_report_name,p_ref_fact,p_cliente,
    p_commercial_name,p_invoice_date,p_sale,p_seller,p_nail_polish,
    p_payments,p_payment_receipts,p_payment_comments,p_invoice_number,
    p_payment_methods,p_check_numbers);

  update public.enterprise_requests
  set result = coalesce(result, '{}'::jsonb)
    || jsonb_build_object('request_fingerprint', request_fingerprint)
  where organization_id = org and request_id = p_request_id;
  if not found then
    insert into public.enterprise_requests(organization_id, request_id, action, result)
      values (org, p_request_id, 'save_report_row',
        jsonb_build_object('request_fingerprint', request_fingerprint));
  end if;
  if p_payment_banks is not null then
    select array_agg(nullif(item #>> '{}','null') order by ordinality)::text[]
      into banks
    from jsonb_array_elements(p_payment_banks) with ordinality as x(item,ordinality);
  else
    banks := coalesce(previous_banks, array_fill(null::text, array[n]));
    while cardinality(banks) < n loop banks := array_append(banks, null::text); end loop;
  end if;
  update public.reportes_ventas set bancos_emisores_abonos = banks
  where organization_id=org and ref_fact=btrim(p_ref_fact)
    and nro_fila=p_row_number and mes_reporte=btrim(p_report_name);
end; $$;

revoke all on function public.enterprise_upsert_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text,text,text),
  public.enterprise_delete_report_payment(
  uuid,text,integer,text,integer,numeric,bigint,text,date,text,text,text),
  public.enterprise_save_report_row(
  uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb,jsonb)
  from public, anon;
grant execute on function public.enterprise_upsert_report_payment(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text,text,text),
  public.enterprise_delete_report_payment(
  uuid,text,integer,text,integer,numeric,bigint,text,date,text,text,text),
  public.enterprise_save_report_row(
  uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb,jsonb)
  to authenticated;

revoke all on function public.enterprise_upsert_report_payment_legacy(
  uuid,text,integer,text,integer,boolean,numeric,bigint,text,date,text,text,
  numeric,bigint,text,date,text,text),
  public.enterprise_delete_report_payment_legacy(
  uuid,text,integer,text,integer,numeric,bigint,text,date,text,text),
  public.enterprise_save_report_row_legacy(
  uuid,integer,text,text,text,text,date,numeric,text,numeric,jsonb,jsonb,jsonb,text,jsonb,jsonb)
  from public, anon, authenticated;

notify pgrst, 'reload schema';

commit;
