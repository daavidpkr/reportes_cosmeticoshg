import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';
import 'report_mobile_invoice_balance.dart';
import 'report_mobile_invoice_number.dart';

class ReportMobileInvoiceLeading extends StatelessWidget {
  const ReportMobileInvoiceLeading({
    required this.number,
    super.key,
  });

  final int number;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReportMobileInvoiceNumber(
            data: ReportMobileInvoiceNumberData(number: number),
          ),
          const SizedBox(width: 10),
        ],
      );
}

class ReportMobileInvoiceTrailing extends StatelessWidget {
  const ReportMobileInvoiceTrailing({
    required this.balance,
    required this.cancelled,
    super.key,
  });

  final double balance;
  final bool cancelled;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReportMobileInvoiceBalance(
            data: ReportMobileInvoiceBalanceData(
              balance: balance,
              cancelled: cancelled,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right,
            size: 22,
            color: context.hg.mutedText,
          ),
        ],
      );
}
