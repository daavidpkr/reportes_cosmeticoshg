import 'package:flutter/material.dart';

import '../services/android_update_controller.dart';
import '../theme/hg_theme.dart';

class UpdatesScreen extends StatefulWidget {
  UpdatesScreen({super.key, AndroidUpdateController? controller})
      : controller = controller ?? AndroidUpdateController.instance;
  final AndroidUpdateController controller;
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.controller.start();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final colors = context.hg;
    final update = c.manifest;
    final installed = c.installed;
    final mandatory =
        update != null && installed != null && update.isMandatoryFor(installed);
    return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 18, 14, 30),
                        children: [
                          Text('Actualizaciones',
                              style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      Theme.of(context).colorScheme.onSurface)),
                          const SizedBox(height: 13),
                          Container(
                              decoration: BoxDecoration(
                                  color: colors.panel,
                                  border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant),
                                  borderRadius: BorderRadius.circular(22)),
                              clipBehavior: Clip.antiAlias,
                              child: Column(children: [
                                _hero(c, update, mandatory),
                                Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (_showVersions(c))
                                            _versions(installed, update),
                                          if (_showVersions(c))
                                            const SizedBox(height: 12),
                                          if (_showVersions(c)) _tag(mandatory),
                                          if (_showVersions(c)) ...[
                                            const SizedBox(height: 12),
                                            Text(update!.description,
                                                style: const TextStyle(
                                                    fontSize: 13.5,
                                                    height: 1.4))
                                          ],
                                          if (c.status ==
                                              AndroidUpdateStatus
                                                  .downloading) ...[
                                            const SizedBox(height: 12),
                                            _progressBar(c.progress),
                                            const SizedBox(height: 5),
                                            Align(
                                                alignment:
                                                    Alignment.centerRight,
                                                child: Text(
                                                    '${(c.progress * 100).toStringAsFixed(0)} %'))
                                          ],
                                          if (c.message != null &&
                                              c.status ==
                                                  AndroidUpdateStatus
                                                      .error) ...[
                                            const SizedBox(height: 12),
                                            Container(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                    color: _dark
                                                        ? const Color(
                                                            0xFF4B2632)
                                                        : const Color(
                                                            0xFFFDE8EC),
                                                    border: Border.all(
                                                        color: const Color(
                                                            0xFFFF1744)),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12)),
                                                child: Text(c.message!))
                                          ],
                                          const SizedBox(height: 12),
                                          _actions(c, mandatory),
                                        ])),
                              ])),
                          const SizedBox(height: 12),
                          Text(
                              '🔒 Solo se descarga desde la última versión pública en GitHub. Antes de instalar se verifican tamaño, SHA-256, paquete, build y firma.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12, color: _muted, height: 1.5)),
                        ])))));
  }

  Widget _hero(AndroidUpdateController c, dynamic update, bool mandatory) {
    final title = switch (c.status) {
      AndroidUpdateStatus.idle => 'Actualizaciones de Android',
      AndroidUpdateStatus.checking => 'Buscando…',
      AndroidUpdateStatus.current => 'Todo al día',
      AndroidUpdateStatus.available ||
      AndroidUpdateStatus.downloading ||
      AndroidUpdateStatus.ready ||
      AndroidUpdateStatus.cancelled =>
        'Nueva versión ${update?.version ?? ''}',
      AndroidUpdateStatus.permissionNeeded => 'Falta un permiso',
      AndroidUpdateStatus.error => 'No se pudo completar'
    };
    final subtitle = switch (c.status) {
      AndroidUpdateStatus.idle => 'Sin consultar',
      AndroidUpdateStatus.checking => 'Consultando la última versión',
      AndroidUpdateStatus.current => 'La aplicación está actualizada',
      AndroidUpdateStatus.available => 'Hay una actualización disponible',
      AndroidUpdateStatus.downloading => 'Descargando y verificando…',
      AndroidUpdateStatus.ready => 'Lista para instalar',
      AndroidUpdateStatus.permissionNeeded => 'Falta autorización de Android',
      AndroidUpdateStatus.cancelled => 'Descarga cancelada',
      AndroidUpdateStatus.error => 'No se pudo completar la operación'
    };
    final icon = switch (c.status) {
      AndroidUpdateStatus.idle => Icons.refresh,
      AndroidUpdateStatus.checking => Icons.hourglass_top,
      AndroidUpdateStatus.current => Icons.check,
      AndroidUpdateStatus.available ||
      AndroidUpdateStatus.downloading ||
      AndroidUpdateStatus.cancelled =>
        Icons.download,
      AndroidUpdateStatus.ready => Icons.inventory_2,
      AndroidUpdateStatus.permissionNeeded => Icons.shield_outlined,
      AndroidUpdateStatus.error => Icons.priority_high
    };
    return Container(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7A1F3D), Color(0xFF3D1A4A)])),
        child: Column(children: [
          Container(
              width: 66,
              height: 66,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(20)),
              child: Icon(icon, size: 30, color: Colors.white)),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: Color(0xFFE4D5E2)))
        ]));
  }

  bool _showVersions(AndroidUpdateController c) =>
      c.manifest != null &&
      c.installed != null &&
      c.status != AndroidUpdateStatus.current &&
      c.status != AndroidUpdateStatus.checking;
  Widget _versions(dynamic installed, dynamic update) => Row(children: [
        Expanded(
            child: _versionBox(
                'Instalada', installed.version, installed.build, false)),
        const SizedBox(width: 10),
        Expanded(
            child:
                _versionBox('Disponible', update.version, update.build, true))
      ]);
  Widget _versionBox(String label, String version, int build, bool newOne) =>
      Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: _soft,
              border:
                  newOne ? Border.all(color: const Color(0xFFC9A24C)) : null,
              borderRadius: BorderRadius.circular(13)),
          child: Column(children: [
            Text(label, style: TextStyle(color: _muted, fontSize: 11.5)),
            Text(version,
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            Text('build $build',
                style: TextStyle(color: _muted, fontSize: 11.5))
          ]));
  Widget _tag(bool mandatory) => Align(
      alignment: Alignment.centerLeft,
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
              border: Border.all(
                  color: mandatory
                      ? const Color(0xFFFF1744)
                      : const Color(0xFFC9A24C)),
              borderRadius: BorderRadius.circular(99)),
          child: Text(
              mandatory
                  ? '🔒 Actualización obligatoria'
                  : 'Actualización opcional',
              style: TextStyle(
                  color: mandatory
                      ? (_dark
                          ? const Color(0xFFFFB3C1)
                          : const Color(0xFFB0002F))
                      : (_dark
                          ? const Color(0xFFFFD27A)
                          : const Color(0xFF7A5A12)),
                  fontSize: 12,
                  fontWeight: FontWeight.w700))));
  Widget _actions(AndroidUpdateController c, bool mandatory) {
    switch (c.status) {
      case AndroidUpdateStatus.checking:
        return const Center(child: CircularProgressIndicator());
      case AndroidUpdateStatus.downloading:
        return _secondary('Cancelar descarga', c.cancel);
      case AndroidUpdateStatus.ready:
        return _primary('Instalar actualización', c.install);
      case AndroidUpdateStatus.permissionNeeded:
        return _primary('Ya autoricé, continuar', c.install);
      case AndroidUpdateStatus.available:
      case AndroidUpdateStatus.cancelled:
        return _primary('Descargar ahora', c.download);
      case AndroidUpdateStatus.error:
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _primary('Reintentar', c.check),
              const SizedBox(height: 10),
              _secondary('Consultar de nuevo', c.check),
            ]);
      case AndroidUpdateStatus.current:
      case AndroidUpdateStatus.idle:
        return _secondary('Buscar actualizaciones', c.check);
    }
  }

  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _soft => _dark ? const Color(0xFF2D232E) : const Color(0xFFF4EEF3);
  Color get _muted => _dark ? const Color(0xFFBBAFBA) : const Color(0xFF6B5C69);

  static final _buttonShape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  static const _buttonText =
      TextStyle(fontSize: 14, fontWeight: FontWeight.w700);

  Widget _primary(String label, VoidCallback onPressed) => DecoratedBox(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
              colors: [Color(0xFF7A1F3D), Color(0xFF4F1F55)])),
      child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              shadowColor: Colors.transparent,
              minimumSize: const Size.fromHeight(50),
              shape: _buttonShape,
              textStyle: _buttonText),
          onPressed: onPressed,
          child: Text(label)));

  Widget _secondary(String label, VoidCallback onPressed) => OutlinedButton(
      style: OutlinedButton.styleFrom(
          backgroundColor: _soft,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          side: const BorderSide(color: Color(0xFF7C5F7A)),
          minimumSize: const Size.fromHeight(50),
          shape: _buttonShape,
          textStyle: _buttonText),
      onPressed: onPressed,
      child: Text(label));

  Widget _progressBar(double value) => Semantics(
      label: 'Progreso de la descarga',
      value: '${(value * 100).toStringAsFixed(0)} %',
      child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: Container(
              height: 12,
              color: _soft,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                  widthFactor: value.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: const DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                    Color(0xFFA84D70),
                    Color(0xFFC9A8D4)
                  ])))))));
}
