import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/payment_calendar_entry.dart';
import '../../../models/payment_calendar_rules.dart';
import '../../../theme/hg_theme.dart';

class ReminderEdit {
  const ReminderEdit(this.date, this.comment);
  final DateTime date;
  final String comment;
}

Future<ReminderEdit?> showRescheduleReminderDialog(
        BuildContext context, PaymentCalendarEntry entry) =>
    showDialog<ReminderEdit>(
      context: context,
      builder: (_) => _RescheduleDialog(entry: entry),
    );

class _RescheduleDialog extends StatefulWidget {
  const _RescheduleDialog({required this.entry});
  final PaymentCalendarEntry entry;
  @override
  State<_RescheduleDialog> createState() => _RescheduleDialogState();
}

class _RescheduleDialogState extends State<_RescheduleDialog> {
  late DateTime _selected;
  late DateTime _view;
  late final TextEditingController _comment;
  bool _confirming = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _selected = dateOnly(widget.entry.reminderDate);
    _view = DateTime(_selected.year, _selected.month, 1);
    _comment = TextEditingController(text: widget.entry.comment);
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  DateTime get _effective => adjustedReminderDate(_selected);
  bool get _adjusted => _effective != _selected;

  @override
  Widget build(BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        backgroundColor: context.hg.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant)),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 780),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _header(context),
              Flexible(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: _body())),
              _footer()
            ])),
      );

  Widget _header(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
        decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: Theme.of(context).brightness == Brightness.dark
                    ? const [Color(0xFF591530), Color(0xFF3D1A4A)]
                    : [
                        context.hg.infoBackground,
                        context.hg.financialSurfaceVariant
                      ]),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(21))),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Reprogramar recordatorio',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 19,
                        fontWeight: FontWeight.w700)),
                Text(
                    'Factura ${widget.entry.invoiceNumber} · ${widget.entry.cliente} · Saldo \$${widget.entry.balance.toStringAsFixed(2)}',
                    style: TextStyle(color: context.hg.mutedText, fontSize: 13),
                    overflow: TextOverflow.ellipsis),
              ])),
          IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close)),
        ]),
      );

  Widget _body() => LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        final calendar = _calendar();
        final details = _details();
        return wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: calendar),
                const SizedBox(width: 20),
                Expanded(child: details)
              ])
            : Column(children: [calendar, const SizedBox(height: 12), details]);
      });

  Widget _calendar() => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: const Color(0xFF1D161E),
            border: Border.all(color: const Color(0xFF493A49)),
            borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(
                onPressed: () => setState(
                    () => _view = DateTime(_view.year, _view.month - 1, 1)),
                icon: const Text('‹', style: TextStyle(fontSize: 28))),
            Text(_monthTitle(),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14.5)),
            IconButton(
                onPressed: () => setState(
                    () => _view = DateTime(_view.year, _view.month + 1, 1)),
                icon: const Text('›', style: TextStyle(fontSize: 28)))
          ]),
          Row(children: [
            for (final day in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
              Expanded(
                  child: Center(
                      child: Text(day,
                          style: const TextStyle(
                              color: Color(0xFF81747F), fontSize: 11))))
          ]),
          const SizedBox(height: 4),
          GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              mainAxisSpacing: 3,
              crossAxisSpacing: 3,
              childAspectRatio: 1.1,
              children: _days()),
          const SizedBox(height: 8),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Legend(color: Color(0xFFA84D70), text: 'Fecha actual'),
            SizedBox(width: 14),
            Legend(color: Color(0xFF7A1F3D), text: 'Nueva fecha')
          ]),
        ]),
      );

  List<Widget> _days() {
    final first = DateTime(_view.year, _view.month, 1);
    final leading = (first.weekday - 1) % 7;
    final count = DateTime(_view.year, _view.month + 1, 0).day;
    return [
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var n = 1; n <= count; n++)
        _day(DateTime(_view.year, _view.month, n))
    ];
  }

  Widget _day(DateTime date) {
    final isOld = dateOnly(widget.entry.reminderDate) == date;
    final isSelected = _effective == date;
    final isRequested = _selected == date && _adjusted;
    final weekend = date.weekday >= DateTime.saturday;
    return InkWell(
        onTap: () => setState(() {
              _selected = date;
              _confirming = false;
              _saved = false;
            }),
        borderRadius: BorderRadius.circular(11),
        child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color:
                    isSelected ? const Color(0xFF7A1F3D) : Colors.transparent,
                border: Border.all(
                    color: isSelected
                        ? const Color(0xFFC9A24C)
                        : isRequested
                            ? const Color(0xFFC9A24C)
                            : isOld
                                ? const Color(0xFFA84D70)
                                : Colors.transparent,
                    style: isRequested && !isSelected
                        ? BorderStyle.solid
                        : BorderStyle.solid,
                    width: isSelected || isRequested || isOld ? 1.5 : 1),
                borderRadius: BorderRadius.circular(11)),
            child: Text('${date.day}',
                style: TextStyle(
                    color: weekend ? const Color(0xFF81747F) : Colors.white,
                    fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.normal,
                    fontSize: 13.5))));
  }

  Widget _details() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child:
                  _dateBox('Fecha actual', widget.entry.reminderDate, false)),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('➜', style: TextStyle(color: Color(0xFFC9A24C)))),
          Expanded(child: _dateBox('Nueva fecha', _effective, true))
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final days in [7, 15, 30])
            Expanded(
                child: Padding(
                    padding: EdgeInsets.only(right: days == 30 ? 0 : 8),
                    child: OutlinedButton(
                        onPressed: () => setState(() {
                              _selected = DateTime(_selected.year,
                                  _selected.month, _selected.day + days);
                              _view =
                                  DateTime(_selected.year, _selected.month, 1);
                              _confirming = false;
                              _saved = false;
                            }),
                        child: Text('+$days días'))))
        ]),
        if (_adjusted) ...[
          const SizedBox(height: 12),
          Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                  color: const Color(0xFF173142),
                  border: Border.all(color: const Color(0xFF00B7FF)),
                  borderRadius: BorderRadius.circular(12)),
              child: Text(
                  'El ${_format(_selected)} cae en fin de semana. El recordatorio se programará para el ${_format(_effective)}.',
                  style: const TextStyle(fontSize: 12.5, height: 1.45)))
        ],
        const SizedBox(height: 12),
        TextField(
            controller: _comment,
            maxLength: 500,
            maxLines: 4,
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
            onChanged: (_) {
              setState(() {
                if (_confirming || _saved) {
                  _confirming = false;
                  _saved = false;
                }
              });
            },
            decoration: const InputDecoration(
                labelText: 'Comentario (opcional)',
                hintText: 'Ej. El cliente pidió pagar la próxima semana',
                alignLabelWithHint: true)),
        Align(
            alignment: Alignment.centerRight,
            child: Text('${_comment.text.length} / 500',
                style:
                    const TextStyle(color: Color(0xFF81747F), fontSize: 11))),
      ]);

  Widget _dateBox(String label, DateTime date, bool isNew) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
          color: isNew ? const Color(0xFF433722) : const Color(0xFF2D232E),
          border: Border.all(
              color: isNew ? const Color(0xFFC9A24C) : const Color(0xFF493A49)),
          borderRadius: BorderRadius.circular(13)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                color: Color(0xFFBBAFBA),
                fontSize: 11,
                fontWeight: FontWeight.w600)),
        Text(_format(date),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            overflow: TextOverflow.ellipsis)
      ]));

  Widget _footer() => Container(
      padding: const EdgeInsets.fromLTRB(20, 13, 20, 13),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFF493A49)))),
      child: Row(children: [
        Expanded(
            child: _confirming
                ? Text(
                    '¿Guardar el recordatorio para el ${_format(_effective)}?',
                    style: const TextStyle(fontSize: 13, height: 1.4))
                : _saved
                    ? Text(
                        '✓ Recordatorio guardado para el ${_format(_effective)}.',
                        style: const TextStyle(fontSize: 13, height: 1.4))
                    : const SizedBox.shrink()),
        TextButton(
            onPressed: _saved
                ? () => setState(() {
                      _saved = false;
                      _confirming = false;
                    })
                : _confirming
                    ? () => setState(() => _confirming = false)
                    : () => Navigator.pop(context),
            child: Text(_saved
                ? 'Cerrar'
                : _confirming
                    ? 'Volver'
                    : 'Cancelar')),
        const SizedBox(width: 8),
        FilledButton(
            onPressed: _saved
                ? null
                : () {
                    if (_confirming) {
                      Navigator.pop(context,
                          ReminderEdit(_effective, _comment.text.trim()));
                    } else {
                      setState(() => _confirming = true);
                    }
                  },
            child: Text(_confirming ? 'Confirmar' : 'Guardar'))
      ]));

  String _monthTitle() {
    const names = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre'
    ];
    final name = names[_view.month - 1];
    return '${name[0].toUpperCase()}${name.substring(1)} ${_view.year}';
  }

  String _format(DateTime value) =>
      '${_weekday(value.weekday)} ${value.day} ${_month(value.month).substring(0, 3)} ${value.year}';
  String _weekday(int value) =>
      const ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'][value - 1];
  String _month(int value) => const [
        'enero',
        'febrero',
        'marzo',
        'abril',
        'mayo',
        'junio',
        'julio',
        'agosto',
        'septiembre',
        'octubre',
        'noviembre',
        'diciembre'
      ][value - 1];
}

class Legend extends StatelessWidget {
  const Legend({required this.color, required this.text, super.key});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
                border: Border.all(color: color, width: 1.5),
                borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(text,
            style: const TextStyle(color: Color(0xFFBBAFBA), fontSize: 11))
      ]);
}
