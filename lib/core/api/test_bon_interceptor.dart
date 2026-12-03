import 'dart:convert';

import 'package:dio/dio.dart';

import '../../features/planning/data/test_bon.dart';

/// Vangt elke aanroep af die over de testbon gaat ([TestBon.id] in het pad,
/// de query of de body), zodat die nooit bij Ridder aankomt:
/// * lezen van de onderdelen krijgt de voorbeeldonderdelen;
/// * ander lezen krijgt een lege lijst;
/// * schrijven (POST/PUT/PATCH/DELETE) krijgt een nepsucces.
///
/// Aanroepen die niets met de testbon te maken hebben gaan gewoon door.
class TestBonInterceptor extends Interceptor {
  static int _teller = 900100000;

  static bool _raaktTestbon(RequestOptions o) {
    const id = TestBon.id;
    if (o.path.contains(id) || o.uri.toString().contains(id)) return true;
    final d = o.data;
    if (d == null || d is FormData) return false;
    try {
      return jsonEncode(d).contains(id);
    } catch (_) {
      return false;
    }
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_raaktTestbon(options)) return handler.next(options);

    final Object data;
    if (options.method.toUpperCase() == 'GET') {
      if (options.path.startsWith('/iqsystem/documents/') &&
          options.path.endsWith('/document')) {
        // Inhoud van een testdocument.
        data = TestBon.voorbeeldPdf();
      } else if (options.path.endsWith('/documents')) {
        data = TestBon.documenten();
      } else if (options.path.contains('/production/joborderdetails')) {
        data = {'data': TestBon.onderdelen()};
      } else {
        data = {'data': <Object>[]};
      }
    } else {
      data = {'id': ++_teller};
    }
    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: data,
      ),
    );
  }
}
