import 'package:flutter/foundation.dart';

/// Shared invalidation channel for confirmed financial mutations.
class PaymentMutationBus extends ChangeNotifier {
  PaymentMutationBus._();

  static final PaymentMutationBus instance = PaymentMutationBus._();
  int _revision = 0;
  int get revision => _revision;

  void notifyConfirmed({String? reference}) {
    _revision++;
    notifyListeners();
  }
}
