import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';

void main() {
  test('genera etiqueta compacta con primer nombre y último apellido', () {
    expect(
      const Vendedor(codigo: '008', nombre: 'Elena Teresa Gómez')
          .etiquetaCompacta,
      '008 - EG',
    );
    expect(
      const Vendedor(codigo: '009', nombre: 'Juan Carlos Pérez Gómez')
          .etiquetaCompacta,
      '009 - JG',
    );
  });

  test('maneja nombres simples y conserva la etiqueta completa', () {
    const seller = Vendedor(codigo: '010', nombre: 'Ana');
    expect(seller.etiquetaCompacta, '010 - A');
    expect(seller.etiqueta, '010 - Ana');
  });
}
