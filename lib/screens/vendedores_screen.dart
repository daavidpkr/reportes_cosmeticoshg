import 'package:flutter/material.dart';

import '../services/vendedores_store.dart';

class VendedoresScreen extends StatelessWidget {
  const VendedoresScreen({required this.store, super.key});
  final VendedoresStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vendedores')),
        body: VendedoresContent(store: store),
      );
}

class _SellerReferenceCard extends StatelessWidget {
  const _SellerReferenceCard(
      {required this.vendedor, required this.onEdit, required this.onDelete});
  final Vendedor vendedor;
  final VoidCallback onEdit, onDelete;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 13),
      decoration: BoxDecoration(
          color: const Color(0xFF251C26),
          border: Border.all(color: const Color(0xFF493A49)),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF7A1F3D), Color(0xFF3D1A4A)]),
                border: Border.all(color: const Color(0xFFC9A24C), width: 2)),
            child: Text(inicialesVendedor(vendedor.nombre),
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800))),
        const SizedBox(width: 13),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(vendedor.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
              decoration: BoxDecoration(
                  color: const Color(0xFF433722),
                  borderRadius: BorderRadius.circular(7)),
              child: Text(vendedor.codigo,
                  style: const TextStyle(
                      color: Color(0xFFF0CF85),
                      fontSize: 12,
                      fontWeight: FontWeight.w700)))
        ])),
        _SellerIconButton(icon: Icons.edit_outlined, onTap: onEdit),
        const SizedBox(width: 8),
        _SellerIconButton(
            icon: Icons.delete_outline, onTap: onDelete, danger: true)
      ]));
}

class _SellerIconButton extends StatelessWidget {
  const _SellerIconButton(
      {required this.icon, required this.onTap, this.danger = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
          onPressed: onTap,
          icon: Icon(icon, size: 20),
          style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF2D232E),
              foregroundColor:
                  danger ? const Color(0xFFFF9FB0) : const Color(0xFFC9A8D4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                      color: danger
                          ? const Color(0xFF8D4356)
                          : const Color(0xFF493A49))))));
}

class _SellerFormDialog extends StatelessWidget {
  const _SellerFormDialog(
      {required this.title,
      required this.submit,
      required this.code,
      required this.name});
  final String title, submit;
  final TextEditingController code, name;
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: code,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Código')),
            const SizedBox(height: 12),
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nombre'))
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, (code.text, name.text)),
                child: Text(submit))
          ]);
}

/// Contenido reutilizable de administración, sin Scaffold ni AppBar.
class VendedoresContent extends StatefulWidget {
  const VendedoresContent({required this.store, super.key});

  final VendedoresStore store;

  @override
  State<VendedoresContent> createState() => _VendedoresContentState();
}

class _VendedoresContentState extends State<VendedoresContent> {
  final _codigo = TextEditingController();
  final _nombre = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _codigo.dispose();
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final guardado = await widget.store.agregar(_codigo.text, _nombre.text);
    if (!mounted) return;
    if (guardado) {
      _codigo.clear();
      _nombre.clear();
      setState(() {});
    } else {
      _mensaje('Ingresa código y nombre. No pueden estar repetidos.');
    }
  }

  Future<void> _editar(Vendedor vendedor) async {
    final codigo = TextEditingController(text: vendedor.codigo);
    final nombre = TextEditingController(text: vendedor.nombre);
    final datos = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Editar vendedor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codigo,
              decoration: const InputDecoration(labelText: 'Código'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nombre,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (codigo.text, nombre.text)),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    codigo.dispose();
    nombre.dispose();
    if (datos == null) return;
    final guardado = await widget.store.editar(vendedor, datos.$1, datos.$2);
    if (!mounted) return;
    if (guardado) {
      setState(() {});
    } else {
      _mensaje('No se pudo editar. Revisa que los datos no estén repetidos.');
    }
  }

  Future<void> _eliminar(Vendedor vendedor) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar vendedor'),
        content: Text('¿Deseas eliminar a ${vendedor.nombre}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await widget.store.eliminar(vendedor);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) _mensaje('No se pudo eliminar el vendedor.');
    }
  }

  void _mensaje(String texto) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));

  @override
  Widget build(BuildContext context) => _buildReference(context);

  Widget _buildReference(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final values = widget.store.vendedores
        .where((v) => '${v.codigo} ${v.nombre}'.toLowerCase().contains(query))
        .toList();
    return ColoredBox(
      color: const Color(0xFF171217),
      child: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 96), children: [
          const Text('Vendedores',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF5EFF4))),
          const SizedBox(height: 4),
          Text(
              '${widget.store.vendedores.length}${widget.store.vendedores.length == 1 ? ' vendedor' : ' vendedores'}',
              style: const TextStyle(fontSize: 13.5, color: Color(0xFFBBAFBA))),
          const SizedBox(height: 16),
          TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o código',
                  prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 10),
          if (values.isEmpty)
            Container(
                padding: const EdgeInsets.all(30),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    border: Border.all(
                        color: const Color(0xFF493A49),
                        style: BorderStyle.solid),
                    borderRadius: BorderRadius.circular(16)),
                child: Text(
                    widget.store.vendedores.isEmpty
                        ? 'Todavía no hay vendedores guardados.'
                        : 'No hay resultados.',
                    style: const TextStyle(color: Color(0xFFBBAFBA))))
          else
            ...values.map((vendedor) => _SellerReferenceCard(
                vendedor: vendedor,
                onEdit: () => _editar(vendedor),
                onDelete: () => _eliminar(vendedor))),
        ]),
        Positioned(
            left: 14,
            right: 14,
            bottom: 16,
            child: FilledButton(
                onPressed: () => _openNewSeller(context),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: const Color(0xFF7A1F3D)),
                child: const Text('+ Nuevo vendedor',
                    style: TextStyle(fontWeight: FontWeight.w700)))),
      ]),
    );
  }

  Future<void> _openNewSeller(BuildContext context) async {
    final code = TextEditingController();
    final name = TextEditingController();
    final result = await showDialog<(String, String)>(
        context: context,
        builder: (_) => _SellerFormDialog(
            title: 'Nuevo vendedor', submit: 'Crear', code: code, name: name));
    code.dispose();
    name.dispose();
    if (result == null) return;
    setState(() {
      _codigo.text = result.$1;
      _nombre.text = result.$2;
    });
    await _guardar();
  }
}
