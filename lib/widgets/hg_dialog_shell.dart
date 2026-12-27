import 'package:flutter/material.dart';

import '../theme/hg_theme.dart';

/// Visual shell shared by the approved Cosméticos HG dialogs.
class HgDialogShell extends StatelessWidget {
  const HgDialogShell({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
    this.maxWidth = 720,
    this.maxHeight = 820,
    this.onClose,
    this.footer,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;
  final double maxWidth;
  final double maxHeight;
  final VoidCallback? onClose;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.hg;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.panel,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF493A49)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(subtitle,
                                  style: const TextStyle(
                                      fontSize: 12, color: Color(0xFFE4D5E2))),
                            ],
                          ),
                        ),
                        if (onClose != null)
                          IconButton(
                            tooltip: 'Cerrar',
                            onPressed: onClose,
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
                      child: child,
                    ),
                  ),
                  if (footer != null)
                    DecoratedBox(
                      decoration: const BoxDecoration(
                          border: Border(
                              top: BorderSide(color: Color(0xFF493A49)))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: footer,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

ButtonStyle hgPrimaryButtonStyle() => FilledButton.styleFrom(
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      backgroundColor: const Color(0xFF6A2046),
    );

ButtonStyle hgSecondaryButtonStyle() => OutlinedButton.styleFrom(
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      side: const BorderSide(color: Color(0xFF7C5F7A)),
    );
