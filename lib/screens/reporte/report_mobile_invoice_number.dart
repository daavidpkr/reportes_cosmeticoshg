import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';

@immutable
class ReportMobileInvoiceNumberData {
  const ReportMobileInvoiceNumberData({required this.number});

  final int number;
}

class ReportMobileInvoiceNumber extends StatelessWidget {
  const ReportMobileInvoiceNumber({
    required this.data,
    super.key,
  });

  final ReportMobileInvoiceNumberData data;

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '${data.number}',
          style: TextStyle(
            color: context.hg.plum,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}
