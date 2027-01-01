import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/fila_venta.dart';
import '../../services/diagnostic_logger.dart';
import '../../services/supabase_reportes_service.dart';
import '../../services/payment_completion.dart';
import '../../services/payment_mutation_bus.dart';
import '../../services/offline_store.dart';
import '../../services/request_id.dart';

enum ReportPaymentStatus {
  saved,
  rejected,
  busy,
  conflict,
  cancelled,
  permission,
  invalid,
  session,
  network,
  server,
  failed,
  pendingOffline,
}

class ReportPaymentResult {
  const ReportPaymentResult(this.status,
      {this.message, this.completedInvoice, this.refreshedRow});

  final ReportPaymentStatus status;
  final String? message;
  final FilaVenta? completedInvoice;
  final FilaVenta? refreshedRow;
  bool get succeeded => status == ReportPaymentStatus.saved;
  bool get shouldOfferReceipt => completedInvoice != null;
}

abstract class ReportPaymentsService {
  Future<FilaVenta> savePayment(FilaVenta row, String reportName);
  Future<FilaVenta> deletePayment(
    FilaVenta row,
    String reportName,
    int index,
    Abono expected,
  );
}

class SupabaseReportPaymentsService implements ReportPaymentsService {
  SupabaseReportPaymentsService(this.service);

  final SupabaseReportesService service;

  @override
  Future<FilaVenta> savePayment(FilaVenta row, String reportName) =>
      service.guardarFila(row, reportName);

  Future<FilaVenta> savePaymentAtomic(
    FilaVenta row,
    String reportName,
    int index,
    Abono payment,
    bool isNew, {
    String? requestId,
  }) =>
      service.guardarAbono(
        fila: row,
        mesReporte: reportName,
        indice: index,
        nuevo: payment,
        esNuevo: isNew,
        requestIdOverride: requestId,
      );

  @override
  Future<FilaVenta> deletePayment(
    FilaVenta row,
    String reportName,
    int index,
    Abono expected,
  ) =>
      service.eliminarAbono(row, reportName, index, expected);

  Future<FilaVenta> deletePaymentWithRequestId(
    FilaVenta row,
    String reportName,
    int index,
    Abono expected,
    String requestId,
  ) =>
      service.eliminarAbono(row, reportName, index, expected,
          requestId: requestId);
}

class ReportPaymentsController {
  ReportPaymentsController({
    required this.service,
    this.onPersisted,
  });

  final ReportPaymentsService service;
  final Future<void> Function()? onPersisted;
  final Set<String> _pending = {};

  Future<void> syncOffline() => OfflineSyncEngine(
        allowedEntities: const {'report_payment', 'report_payment_delete'},
        replay: (operation) async {
          if (operation.entity == 'report_payment_delete') {
            final payload = operation.payload;
            final result = await delete(
              row: FilaVenta.fromJson(
                  Map<String, dynamic>.from(payload['row'] as Map)),
              reportName: payload['report_name'].toString(),
              index: (payload['index'] as num).toInt(),
              requestId: operation.requestId,
            );
            if (!result.succeeded) {
              throw StateError(
                  result.message ?? 'No se pudo sincronizar la eliminación.');
            }
            return;
          }
          if (operation.entity != 'report_payment') {
            throw StateError(
                'Entidad offline no registrada: ${operation.entity}');
          }
          final payload = operation.payload;
          final result = await save(
            row: FilaVenta.fromJson(
                Map<String, dynamic>.from(payload['row'] as Map)),
            reportName: payload['report_name'].toString(),
            index: (payload['index'] as num).toInt(),
            payment: Abono.fromJson(
                Map<String, dynamic>.from(payload['payment'] as Map)),
            isNew: payload['is_new'] == true,
            requestId: operation.requestId,
          );
          if (!result.succeeded) {
            throw StateError(
                result.message ?? 'No se pudo sincronizar el abono.');
          }
        },
      ).sync();

  ReportPaymentStatus _statusFromError(Object error) {
    final message = error is PostgrestException
        ? '${error.code} ${error.message} ${error.details} ${error.hint}'
            .toLowerCase()
        : error.toString().toLowerCase();
    if (message.contains('payment_conflict') ||
        message.contains('reload_and_confirm')) {
      return ReportPaymentStatus.conflict;
    }
    if (message.contains('invoice_cancelled')) {
      return ReportPaymentStatus.cancelled;
    }
    if (message.contains('permission') || message.contains('42501')) {
      return ReportPaymentStatus.permission;
    }
    if (message.contains('invalid_payment') ||
        message.contains('23514') ||
        message.contains('payment_methods_check') ||
        message.contains('invalid payment method')) {
      return ReportPaymentStatus.invalid;
    }
    if (message.contains('jwt') ||
        message.contains('session') ||
        message.contains('unauthorized') ||
        message.contains('401')) {
      return ReportPaymentStatus.session;
    }
    if (message.contains('timeout') ||
        message.contains('socket') ||
        message.contains('network') ||
        message.contains('connection')) {
      return ReportPaymentStatus.network;
    }
    if (message.contains('500') ||
        message.contains('502') ||
        message.contains('503') ||
        message.contains('server')) {
      return ReportPaymentStatus.server;
    }
    return ReportPaymentStatus.failed;
  }

  Future<ReportPaymentResult> save({
    required FilaVenta row,
    required String reportName,
    required int index,
    required Abono payment,
    bool isNew = false,
    bool fullPayment = false,
    String? requestId,
  }) async {
    if (row.anulada) {
      return const ReportPaymentResult(
        ReportPaymentStatus.rejected,
        message: 'Factura anulada',
      );
    }
    if (fullPayment && row.pagada) {
      return const ReportPaymentResult(
        ReportPaymentStatus.rejected,
        message: 'Factura pagada',
      );
    }
    if (index < 0 || (!isNew && index >= row.abonos.length)) {
      return const ReportPaymentResult(ReportPaymentStatus.rejected);
    }
    final current = isNew ? Abono() : row.abonos[index];
    final proposedTotalCents = row.abonos.fold<int>(
          0,
          (sum, item) => sum + moneyCents(item.valor),
        ) -
        moneyCents(current.valor) +
        moneyCents(payment.valor);
    if (moneyCents(payment.valor) <= 0 ||
        proposedTotalCents > moneyCents(row.venta)) {
      return const ReportPaymentResult(
        ReportPaymentStatus.rejected,
        message: 'Sobrepago o valor inválido',
      );
    }
    final identity = row.referencia.trim().isEmpty
        ? 'row:${row.numero}'
        : row.referencia.trim();
    final key = '$reportName:$identity:$index';
    if (!_pending.add(key)) {
      return const ReportPaymentResult(ReportPaymentStatus.busy);
    }
    final rowSnapshot = FilaVenta.fromJson(row.toJson());
    final proposedPayment = Abono.fromJson(payment.toJson());
    // Allocate the id before the first network attempt. It is the identity of
    // this mutation, including a timeout, a lost response and offline replay.
    final operationRequestId = requestId ?? newRequestId();
    final proposal = FilaVenta.fromJson(row.toJson());
    if (isNew) {
      proposal.abonos.add(proposedPayment);
    } else {
      proposal.abonos[index] = proposedPayment;
    }
    final durableRemoteMutation = service is SupabaseReportPaymentsService;
    OfflineOperation? pendingOperation;
    if (durableRemoteMutation) {
      final session = Supabase.instance.client.auth.currentSession;
      final organizationId =
          session?.user.userMetadata?['organization_id']?.toString() ??
              session?.user.appMetadata['organization_id']?.toString() ??
              '';
      if (session == null || organizationId.isEmpty) {
        _pending.remove(key);
        return const ReportPaymentResult(
          ReportPaymentStatus.session,
          message: 'Se requiere una sesión y organización autorizadas.',
        );
      }
      pendingOperation = OfflineOperation(
        id: operationRequestId,
        userId: session.user.id,
        organizationId: organizationId,
        entity: 'report_payment',
        requestId: operationRequestId,
        payload: {
          'row': rowSnapshot.toJson(),
          'report_name': reportName,
          'index': index,
          'payment': proposedPayment.toJson(),
          'is_new': isNew,
        },
        createdAt: DateTime.now().toUtc(),
      );
    }
    try {
      // The durable record is written before the first network attempt. If
      // the response is lost, replay keeps this same request_id.
      if (pendingOperation != null) {
        await OfflineOutbox.instance.enqueue(pendingOperation);
      }
      final confirmed = service is SupabaseReportPaymentsService
          ? await (service as SupabaseReportPaymentsService).savePaymentAtomic(
              row, reportName, index, proposedPayment, isNew,
              requestId: operationRequestId)
          : await service.savePayment(proposal, reportName);
      _replacePayments(row, confirmed);
      if (durableRemoteMutation) {
        await OfflineOutbox.instance.remove(operationRequestId);
      }
      PaymentMutationBus.instance.notifyConfirmed(reference: row.referencia);
      await _notifyPersisted();
      final completed = isFullPaymentTransition(rowSnapshot, confirmed)
          ? FilaVenta.fromJson(confirmed.toJson())
          : null;
      return ReportPaymentResult(
        ReportPaymentStatus.saved,
        completedInvoice: completed,
      );
    } catch (error) {
      unawaited(_logFailure('edit', error));
      final status = _statusFromError(error);
      final queued = durableRemoteMutation
          ? await OfflineOutbox.instance.all()
          : const <OfflineOperation>[];
      final existing = queued.where((item) => item.id == operationRequestId);
      if (existing.isNotEmpty) {
        final state = status == ReportPaymentStatus.network
            ? OfflineOperationState.recoverableError
            : status == ReportPaymentStatus.conflict
                ? OfflineOperationState.conflict
                : status == ReportPaymentStatus.session
                    ? OfflineOperationState.pendingAuthentication
                    : OfflineOperationState.requiresReview;
        await OfflineOutbox.instance.update(existing.first.copyWith(
          state: state,
          lastError: error.toString(),
        ));
        if (status == ReportPaymentStatus.network) {
          return const ReportPaymentResult(
            ReportPaymentStatus.pendingOffline,
            message:
                'Abono guardado localmente; se sincronizará al recuperar conexión.',
          );
        }
      }
      if (error is ReportPaymentConflictException) {
        _replacePayments(row, error.snapshot);
      }
      return ReportPaymentResult(
        status,
        message: error.toString(),
        refreshedRow:
            error is ReportPaymentConflictException ? error.snapshot : null,
      );
    } finally {
      _pending.remove(key);
    }
  }

  Future<ReportPaymentResult> addPayment({
    required FilaVenta row,
    required String reportName,
    required Abono payment,
  }) =>
      save(
        row: row,
        reportName: reportName,
        index: row.abonos.length,
        payment: payment,
        isNew: true,
      );

  Future<ReportPaymentResult> payInFull({
    required FilaVenta row,
    required String reportName,
    required Abono payment,
  }) =>
      save(
        row: row,
        reportName: reportName,
        index: row.abonos.length,
        payment: payment,
        isNew: true,
        fullPayment: true,
      );

  Future<ReportPaymentResult> delete({
    required FilaVenta row,
    required String reportName,
    required int index,
    String? requestId,
  }) async {
    if (row.anulada || index < 0 || index >= row.abonos.length) {
      return const ReportPaymentResult(ReportPaymentStatus.rejected);
    }
    final identity = row.referencia.trim().isEmpty
        ? 'row:${row.numero}'
        : row.referencia.trim();
    final key = '$reportName:$identity:delete:$index';
    if (!_pending.add(key)) {
      return const ReportPaymentResult(ReportPaymentStatus.busy);
    }
    final operationRequestId = requestId ?? newRequestId();
    final durableRemoteMutation = service is SupabaseReportPaymentsService;
    OfflineOperation? pendingOperation;
    if (durableRemoteMutation) {
      final session = Supabase.instance.client.auth.currentSession;
      final organizationId =
          session?.user.userMetadata?['organization_id']?.toString() ??
              session?.user.appMetadata['organization_id']?.toString() ??
              '';
      if (session == null || organizationId.isEmpty) {
        _pending.remove(key);
        return const ReportPaymentResult(
          ReportPaymentStatus.session,
          message: 'Se requiere una sesión y organización autorizadas.',
        );
      }
      pendingOperation = OfflineOperation(
        id: operationRequestId,
        userId: session.user.id,
        organizationId: organizationId,
        entity: 'report_payment_delete',
        requestId: operationRequestId,
        payload: {
          'row': row.toJson(),
          'report_name': reportName,
          'index': index,
          'expected': row.abonos[index].toJson(),
        },
        createdAt: DateTime.now().toUtc(),
      );
    }
    try {
      if (pendingOperation != null) {
        await OfflineOutbox.instance.enqueue(pendingOperation);
      }
      final confirmed = service is SupabaseReportPaymentsService
          ? await (service as SupabaseReportPaymentsService)
              .deletePaymentWithRequestId(
                  FilaVenta.fromJson(row.toJson()),
                  reportName,
                  index,
                  Abono.fromJson(row.abonos[index].toJson()),
                  operationRequestId)
          : await service.deletePayment(
              FilaVenta.fromJson(row.toJson()),
              reportName,
              index,
              Abono.fromJson(row.abonos[index].toJson()),
            );
      _replacePayments(row, confirmed);
      if (durableRemoteMutation) {
        await OfflineOutbox.instance.remove(operationRequestId);
      }
      PaymentMutationBus.instance.notifyConfirmed(reference: row.referencia);
      await _notifyPersisted();
      return const ReportPaymentResult(ReportPaymentStatus.saved);
    } catch (error) {
      unawaited(_logFailure('delete', error));
      if (error is ReportPaymentConflictException) {
        _replacePayments(row, error.snapshot);
      }
      final status = _statusFromError(error);
      if (pendingOperation != null) {
        final queued = await OfflineOutbox.instance.all();
        final existing = queued.where((item) => item.id == operationRequestId);
        if (existing.isNotEmpty) {
          final state = status == ReportPaymentStatus.network
              ? OfflineOperationState.recoverableError
              : status == ReportPaymentStatus.conflict
                  ? OfflineOperationState.conflict
                  : status == ReportPaymentStatus.session
                      ? OfflineOperationState.pendingAuthentication
                      : OfflineOperationState.requiresReview;
          await OfflineOutbox.instance.update(existing.first.copyWith(
            state: state,
            lastError: error.toString(),
          ));
          if (status == ReportPaymentStatus.network) {
            return const ReportPaymentResult(
              ReportPaymentStatus.pendingOffline,
              message:
                  'Eliminación guardada localmente; se sincronizará al recuperar conexión.',
            );
          }
        }
      }
      return ReportPaymentResult(
        status,
        message: error.toString(),
        refreshedRow:
            error is ReportPaymentConflictException ? error.snapshot : null,
      );
    } finally {
      _pending.remove(key);
    }
  }

  void _replacePayments(FilaVenta target, FilaVenta confirmed) {
    target.abonos
      ..clear()
      ..addAll(confirmed.abonos.map((item) => Abono.fromJson(item.toJson())));
  }

  Future<void> _logFailure(String operation, Object error) =>
      DiagnosticLogger.instance.error(
        'Abonos',
        'Fallo al $operation abono',
        code: error is PostgrestException ? error.code : 'client_error',
        error: error,
        context: {
          'operation': operation,
          if (error is PostgrestException) ...{
            'postgrest_message': error.message,
            'postgrest_details': error.details,
            'postgrest_hint': error.hint,
          },
        },
      );

  Future<void> _notifyPersisted() async {
    try {
      await onPersisted?.call();
    } catch (error) {
      // The remote mutation has already been confirmed. A refresh/listener
      // failure must not turn a successful payment operation into a false
      // network/server error or trigger a second mutation.
      unawaited(_logFailure('refresh after payment mutation', error));
    }
  }
}
