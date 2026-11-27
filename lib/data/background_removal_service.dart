import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';

/// One failed cutout request. [code] is the function's `error` value (or the
/// client-side equivalent), stable enough for the UI to branch on.
class BackgroundRemovalException implements Exception {
  const BackgroundRemovalException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// Photo cutout boundary: the widget tree never talks to ApyHub directly.
abstract class BackgroundRemovalService {
  /// Returns a transparent PNG cutout of [image] (JPEG, PNG or WebP bytes).
  ///
  /// Throws [BackgroundRemovalException]; the caller keeps its original bytes.
  Future<Uint8List> removeBackground(Uint8List image);
}

/// Calls the `remove-background` Edge Function, which holds `APY_TOKEN`.
///
/// The function answers with `image/png`, so the response is read as bytes and
/// checked for a PNG header before it ever reaches an `Image.memory`.
class SupabaseBackgroundRemovalService implements BackgroundRemovalService {
  SupabaseBackgroundRemovalService({
    http.Client? client,
    this.timeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client();

  final http.Client _client;

  final Duration timeout;

  /// A phone photo over this size is a mistake, not a photo worth uploading.
  static const int maxUploadBytes = 10 * 1024 * 1024;

  static const List<int> _pngMagic = [0x89, 0x50, 0x4e, 0x47];

  @override
  Future<Uint8List> removeBackground(Uint8List image) async {
    if (image.isEmpty) throw const BackgroundRemovalException('empty_image');
    if (image.length > maxUploadBytes) {
      throw const BackgroundRemovalException('image_too_large');
    }

    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('${SupabaseConfig.url}/functions/v1/remove-background'),
          )
          ..headers.addAll({
            // The same pair the Supabase client sends when it invokes a function.
            'apikey': SupabaseConfig.publishableKey,
            'Authorization': 'Bearer ${SupabaseConfig.publishableKey}',
          })
          ..files.add(
            http.MultipartFile.fromBytes('image', image, filename: 'photo.jpg'),
          );

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const BackgroundRemovalException('timeout');
    } catch (_) {
      throw const BackgroundRemovalException('offline');
    }

    if (response.statusCode != 200) {
      throw BackgroundRemovalException(_errorCode(response));
    }
    final bytes = response.bodyBytes;
    if (!_looksLikePng(bytes)) {
      throw const BackgroundRemovalException('unexpected_response');
    }
    return bytes;
  }

  static bool _looksLikePng(Uint8List bytes) {
    if (bytes.length < _pngMagic.length) return false;
    for (var i = 0; i < _pngMagic.length; i++) {
      if (bytes[i] != _pngMagic[i]) return false;
    }
    return true;
  }

  /// Prefer the function's own `error` code; fall back to the HTTP status.
  static String _errorCode(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map && body['error'] is String) {
        final code = body['error'] as String;
        if (code.isNotEmpty) return code;
      }
    } on FormatException {
      // Not JSON: an edge runtime or gateway error page.
    }
    return 'background_removal_${response.statusCode}';
  }
}
