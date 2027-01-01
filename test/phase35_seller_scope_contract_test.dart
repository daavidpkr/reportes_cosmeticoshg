import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261231150000_scope_seller_save_rpc.sql',
  ).readAsStringSync();
  final store = File('lib/services/vendedores_store.dart').readAsStringSync();
  final audit = File(
    'supabase/verification/phase35_seller_scope_audit.sql',
  ).readAsStringSync();

  test('RPC de vendedores queda limitado a la organización actual', () {
    expect(migration, contains('require_current_organization_id()'));
    expect(migration,
        contains('where organization_id = org and codigo = old_code'));
    expect(migration,
        contains('where organization_id = org and codigo = clean_code'));
    expect(migration, contains('vendedores_pkey'));
    expect(migration, contains('PRIMARY KEY (organization_id, codigo)'));
    expect(migration,
        isNot(contains('seller code belongs to another organization')));
  });

  test('Store no reutiliza el catálogo global de otra organización', () {
    expect(store, contains(r"final migrationKey = '$_claveMigracion:$org';"));
    expect(
        store, contains(r"getStringList('$_clave:$_resolvedOrganizationId')"));
    expect(store, contains(".eq('organization_id', org)"));
    expect(store, contains('VendedoresStoreError.duplicate'));
    expect(store, contains('VendedoresStoreError.permission'));
  });

  test('auditoría remota cubre RPC, constraints, RLS e índices', () {
    expect(audit, contains('pg_get_functiondef'));
    expect(audit, contains('pg_constraint'));
    expect(audit, contains('pg_policies'));
    expect(audit, contains('pg_indexes'));
  });
}
