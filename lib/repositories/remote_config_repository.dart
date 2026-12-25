import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hacki/config/constants.dart';

class RemoteConfigRepository {
  RemoteConfigRepository({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;
  static const String _path =
      'https://raw.githubusercontent.com/Livinglist/Hacki/master/assets/';

  Future<Map<String, dynamic>> fetchRemoteConfig() async {
    final String data;
    if (kReleaseMode) {
      final Response<String> response = await _dio.get<String>(
        '${_path}remote-config.json',
        options: Options(
          responseType: ResponseType.plain,
          connectTimeout: AppDurations.tenSeconds,
          receiveTimeout: AppDurations.tenSeconds,
        ),
      );
      data = response.data ?? '';
    } else {
      data = await rootBundle.loadString('assets/remote-config-dev.json');
    }
    final Object? json = jsonDecode(data);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Expected a remote config JSON object.');
    }
    return json;
  }
}
