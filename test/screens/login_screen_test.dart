import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:engine_energy_app/core/api/api_client.dart';
import 'package:engine_energy_app/core/api/api_config.dart';
import 'package:engine_energy_app/core/auth/auth_service.dart';
import 'package:engine_energy_app/screens/login_screen.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Beantwoordt de Ridder-aanroepen van het inlogscherm zonder netwerk.
class _NepRidder implements HttpClientAdapter {
  bool medewerkersLukt = true;
  bool loginLukt = true;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final isLogin = options.path.contains('login');
    if (!(isLogin ? loginLukt : medewerkersLukt)) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'geen verbinding',
      );
    }
    final Object body = isLogin
        ? {'id': 1, 'employee': 6}
        : [
            {'id': 7, 'recordTag': 'Jan Jansen', 'code': 'JJ', 'service': true},
            {'id': 8, 'recordTag': 'Kantoor', 'code': 'KA', 'service': false},
          ];
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

const _hoofdknop = 'Inloggen met Engine Energy account';
const _link = 'Inloggen met een ander account';

void main() {
  late _NepRidder ridder;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiConfig.environment = ApiEnvironment.test;
    addTearDown(() => ApiConfig.environment = ApiEnvironment.live);
    ridder = _NepRidder();
    ApiClient.instance.serviceRemoteDio.httpClientAdapter = ridder;
    AuthService.instance.isLoggedInListenable.value = false;
  });

  // Net als AuthGate in main.dart: het inlogscherm wordt na inloggen vervangen.
  Future<void> start(WidgetTester tester) => tester.pumpWidget(
    CupertinoApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: AuthService.instance.isLoggedInListenable,
        builder: (_, ingelogd, _) =>
            ingelogd ? const Text('Ingelogd') : const LoginScreen(),
      ),
    ),
  );

  Future<void> openAnderAccount(WidgetTester tester) async {
    await tester.tap(find.text(_link));
    await tester.pumpAndSettle();
  }

  Future<void> kiesJan(WidgetTester tester) async {
    await tester.tap(find.text('Kies een monteur'));
    await tester.pumpAndSettle();
    expect(find.text('Kantoor'), findsNothing);
    await tester.tap(find.text('Gereed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inloggen als monteur'));
    await tester.pumpAndSettle();
  }

  testWidgets('toont alleen de hoofdknop en de link', (tester) async {
    await start(tester);
    await tester.pumpAndSettle();

    expect(find.text(_hoofdknop), findsOneWidget);
    expect(find.text(_link), findsOneWidget);
    expect(find.text('Testomgeving'), findsOneWidget);
    expect(find.text('Inloggen met Google'), findsNothing);
    expect(find.text('Kies een monteur'), findsNothing);
  });

  testWidgets('hoofdknop toont een melding als inloggen niet kan', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text(_hoofdknop));
    await tester.pumpAndSettle();
    expect(find.textContaining('Firebase is niet gestart'), findsOneWidget);
    expect(find.text(_hoofdknop), findsOneWidget);
  });

  testWidgets('link opent Google en monteurkeuze, en terug werkt', (
    tester,
  ) async {
    await start(tester);
    await openAnderAccount(tester);
    expect(find.text('Inloggen met Google'), findsOneWidget);
    expect(find.text('Kies een monteur'), findsOneWidget);

    await tester.tap(find.byType(CupertinoNavigationBarBackButton));
    await tester.pumpAndSettle();
    expect(find.text(_hoofdknop), findsOneWidget);
  });

  testWidgets('live is er geen monteurkeuze', (tester) async {
    ApiConfig.environment = ApiEnvironment.live;
    await start(tester);
    await openAnderAccount(tester);
    expect(find.text('Inloggen met Google'), findsOneWidget);
    expect(find.text('Kies een monteur'), findsNothing);
    expect(find.text('Inloggen als monteur'), findsNothing);
  });

  testWidgets('monteur kiezen logt in en sluit de pagina', (tester) async {
    await start(tester);
    await openAnderAccount(tester);
    await kiesJan(tester);
    expect(AuthService.instance.currentEmployee?.name, 'Jan Jansen');
    expect(find.text('Ingelogd'), findsOneWidget);
    expect(find.text('Ander account'), findsNothing);
  });

  testWidgets('mislukte monteur-login blijft op de pagina met melding', (
    tester,
  ) async {
    ridder.loginLukt = false;
    await start(tester);
    await openAnderAccount(tester);
    await kiesJan(tester);
    expect(find.textContaining('Geen verbinding'), findsOneWidget);
    expect(find.text('Ander account'), findsOneWidget);
  });

  testWidgets('monteurs opnieuw ophalen na een fout', (tester) async {
    ridder.medewerkersLukt = false;
    await start(tester);
    await openAnderAccount(tester);
    expect(find.textContaining('Kon monteurs niet ophalen'), findsOneWidget);

    ridder.medewerkersLukt = true;
    await tester.tap(find.text('Opnieuw proberen'));
    await tester.pumpAndSettle();
    expect(find.text('Kies een monteur'), findsOneWidget);
  });
}
