import 'dart:typed_data';
import '../../../core/errors/app_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../attendance/domain/attendance_models.dart';
import '../../leave/domain/leave_repository.dart';

String displayAmount(Object? value, int scale) {
  if (value == null) return 'Not available';
  final text = value.toString();
  if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text) || scale < 0 || scale > 4) {
    return text;
  }
  final parts = text.split('.');
  final fraction = parts.length > 1 ? parts[1] : '';
  if (fraction.length > scale &&
      fraction.substring(scale).contains(RegExp('[1-9]'))) {
    return text;
  }
  return parts[0] +
      (scale == 0
          ? ''
          : '.${fraction.padRight(scale, '0').substring(0, scale)}');
}

class PayrollRepository {
  PayrollRepository(this.invoke);
  final ModuleRpc invoke;
  Future<Json> workspace(String company, String? period) async {
    try {
      return object(
        await invoke('get_payroll_workspace', {
          'p_company_id': company,
          'p_period_id': period,
        }),
      );
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202' || e.code == '42883') {
        return {'available': false};
      }
      rethrow;
    }
  }

  Future<Json> command(String name, Json values, String key) async =>
      object(await invoke(name, {...values, 'p_key': key}));
  Future<Json> item(String id) async =>
      object(await invoke('get_payroll_item', {'p_item_id': id}));
  Future<Uint8List> payslip(String id) =>
      throw UnsupportedError('Payslip service is unavailable');
}

class SupabasePayrollRepository extends PayrollRepository {
  SupabasePayrollRepository(this.client)
    : super((n, v) => client.rpc(n, params: v));
  final SupabaseClient client;
  @override
  Future<Uint8List> payslip(String id) async {
    try {
      final response = await client.functions.invoke(
        'generate-payslip',
        body: {'item_id': id},
      );
      final data = object(response.data);
      if (response.status != 200 || data['object_name'] is! String) {
        throw const WorkflowFailure(
          'The payslip service could not generate this document.',
        );
      }
      return client.storage
          .from('workforce-payslips')
          .download(data['object_name'] as String);
    } on FunctionException catch (e) {
      final code = object(e.details)['error'];
      throw WorkflowFailure(switch (code) {
        'UNSUPPORTED_PAYSLIP_SCRIPT' =>
          'This name uses a script not yet supported by the payslip font. Contact your administrator.',
        'PAYROLL_NOT_FINALIZED' =>
          'Finalize payroll before generating its payslip.',
        'NOT_FOUND_OR_FORBIDDEN' || 'UNAUTHENTICATED' =>
          'This payslip is unavailable with your current session and permissions.',
        _ =>
          e.status == 404
              ? 'The payslip service has not been activated yet.'
              : 'The payslip service is unavailable. Please retry later.',
      });
    }
  }
}
