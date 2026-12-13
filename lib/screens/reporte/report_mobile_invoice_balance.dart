import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';

@immutable
class ReportMobileInvoiceBalanceData {
  const ReportMobileInvoiceBalanceData({
    required this.balance,
    required this.cancelled,
  });

  final double balance;
  final bool cancelled;
}

class ReportMobileInvoiceBalance extends StatelessWidget {
  const ReportMobileInvoiceBalance({
    required this.data,
    super.key,
  });

  final ReportMobileInvoiceBalanceData data;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            data.cancelled ? 'ANULADA' : '\$${data.balance.toStringAsFixed(2)}',
            style: TextStyle(
              color: context.hg.burgundy,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'saldo',
            style: TextStyle(
              color: context.hg.mutedText,
              fontSize: 10.5,
            ),
          ),
        ],
      );
}
