begin;

-- Production-confirmed correction for historical NULL payment methods.
-- This migration intentionally contains no RPC changes.
alter table public.reportes_ventas
  drop constraint if exists reportes_ventas_payment_methods_check;

alter table public.reportes_ventas
  add constraint reportes_ventas_payment_methods_check check (
    metodos_pago_abonos is null or (
      array_ndims(metodos_pago_abonos) = 1
      and cardinality(metodos_pago_abonos) =
          jsonb_array_length(coalesce(abonos, '[]'::jsonb))
      and array_remove(metodos_pago_abonos, null::text) <@
          array['transferencia', 'efectivo', 'cheque']::text[]
    )
  );

notify pgrst, 'reload schema';
commit;
