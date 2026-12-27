import 'package:flutter/material.dart';

/// Drop-in visual dialog for the approved report and payment windows.
/// It keeps the existing title/content/actions API while providing the
/// authorized Cosméticos HG header and spacing.
class HgAlertDialog extends StatelessWidget {
  const HgAlertDialog({
    required this.title,
    this.content,
    this.actions,
    this.icon = Icons.info_outline,
    this.width = 560,
    super.key,
  });

  final Widget title;
  final Widget? content;
  final List<Widget>? actions;
  final IconData icon;
  final double width;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width, maxHeight: 820),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF251C26),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF493A49)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF591530), Color(0xFF3D1A4A)],
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .20),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(icon, size: 19),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DefaultTextStyle.merge(
                            style: const TextStyle(
                                fontSize: 16.5, fontWeight: FontWeight.w700),
                            child: title,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  if (content != null)
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 15, 16, 8),
                        child: Material(
                          color: const Color(0xFF251C26),
                          child: DefaultTextStyle.merge(
                            style:
                                const TextStyle(fontSize: 13.5, height: 1.45),
                            child: content!,
                          ),
                        ),
                      ),
                    ),
                  if (actions != null)
                    DecoratedBox(
                      decoration: const BoxDecoration(
                          border: Border(
                              top: BorderSide(color: Color(0xFF493A49)))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: actions!,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}
