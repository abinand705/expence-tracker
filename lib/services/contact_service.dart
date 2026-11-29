import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> submitForm(Map<String, dynamic> formData, {http.Client? client}) async {
  String? apiKey;
  String? apiUrl;

  try {
    if (dotenv.isInitialized) {
      apiKey = dotenv.env['FORMCONNECT_API_KEY'];
      apiUrl = dotenv.env['FORMCONNECT_API_URL'];
    }
  } catch (_) {}

  apiKey ??= 'fc_live_09a08edc9b883d8dcf9735c5a71d2099';
  final url = Uri.parse(
    apiUrl ?? 'https://formconnect.onrender.com/api/submit',
  );

  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'apiKey': apiKey,
        'data': formData,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      debugPrint('Form submitted successfully: ${response.body}');
    } else {
      throw Exception('Failed to submit form (${response.statusCode}): ${response.body}');
    }
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }
}
