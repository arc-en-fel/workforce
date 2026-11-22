import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../attendance/domain/attendance_models.dart';

typedef ModuleRpc = Future<dynamic> Function(String, Json);

class LeaveRepository {
  LeaveRepository(this.invoke);
  final ModuleRpc invoke;
  Future<Json> workspace(
    String company,
    String from,
    String to, {
    String status = 'all',
    String? employee,
  }) async {
    try {
      return object(
        await invoke('get_leave_workspace', {
          'p_company_id': company,
          'p_from': from,
          'p_to': to,
          'p_status': status,
          'p_employee_id': employee,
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
  Future<Json> preview(Json values) async =>
      object(await invoke('preview_leave_request', values));
  Future<Json> ledger(String company, String account) async => object(
    await invoke('get_leave_ledger', {
      'p_company_id': company,
      'p_account_id': account,
    }),
  );
  Future<String> upload(
    String company,
    String name,
    String mime,
    Uint8List bytes,
    String key,
  ) => throw UnsupportedError('Document storage is unavailable');
  Future<Uint8List> download(String attachment) =>
      throw UnsupportedError('Document storage is unavailable');
}

class SupabaseLeaveRepository extends LeaveRepository {
  SupabaseLeaveRepository(this.client)
    : super((name, values) => client.rpc(name, params: values));
  final SupabaseClient client;
  @override
  Future<String> upload(
    String company,
    String name,
    String mime,
    Uint8List bytes,
    String key,
  ) async {
    final item = await command('prepare_leave_attachment', {
      'p_company_id': company,
      'p_name': name,
      'p_mime': mime,
      'p_size': bytes.length,
    }, key);
    try {
      await client.storage
          .from('workforce-leave-documents')
          .uploadBinary(
            item['object_name'] as String,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
    } on StorageException catch (e) {
      if (e.statusCode != '409') rethrow;
    }
    return item['id'] as String;
  }

  @override
  Future<Uint8List> download(String attachment) async {
    final row = await client
        .from('leave_attachments')
        .select('object_name')
        .eq('id', attachment)
        .single();
    return client.storage
        .from('workforce-leave-documents')
        .download(row['object_name'] as String);
  }
}
