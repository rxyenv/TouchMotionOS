import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum PhysioRequestType { consultation, appointment }

/// Submits requests to the same backend used by the Store.
class PhysioService {
  PhysioService({String? backendUrl})
    : _backendUrl = backendUrl ??
          Platform.environment['TOMORO_BACKEND'] ?? 'http://localhost:8000';

  final String _backendUrl;

  Future<void> submit(String patientName, PhysioRequestType type) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    try {
      await (() async {
        final request = await client.postUrl(
          Uri.parse('${_backendUrl.replaceFirst(RegExp(r'/+$'), '')}/physio/requests'),
        );
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({
          'patient_name': patientName,
          'request_type': type.name,
        }));
        final response = await request.close();
        final body = await utf8.decoder.bind(response).join();
        if (response.statusCode != HttpStatus.created) {
          throw const HttpException('Physio request was not accepted');
        }
        final receipt = jsonDecode(body);
        if (receipt is! Map || receipt['id'] is! String ||
            (receipt['id'] as String).isEmpty || receipt['status'] != 'pending') {
          throw const FormatException('Invalid physio request receipt');
        }
      })().timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }
}
