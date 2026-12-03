import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_config.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/firebase/firebase_bootstrap.dart';

/// Pushmeldingen van kantoor (via de meldingen-webapp in `tools/meldingen`).
///
/// Het toestel meldt zich aan met een Firebase-token in de collectie
/// `meldingTokens` (document-id = token). De webapp zoekt daar op wie een
/// melding moet krijgen. Bij uitloggen verdwijnt het token weer, zodat een
/// gedeeld toestel geen meldingen van de vorige gebruiker krijgt.
class PushService {
  PushService._();
  static final instance = PushService._();

  static const collectie = 'meldingTokens';

  StreamSubscription<String>? _verversing;
  String? _token;

  /// Vraagt (eenmalig) toestemming en registreert het toestel voor de
  /// ingelogde medewerker. Fouten blijven stil: een melding is nooit reden
  /// om de app te storen.
  Future<void> start() async {
    try {
      final medewerker = AuthService.instance.currentEmployee;
      if (medewerker == null || !FirebaseBootstrap.isReady) return;

      final messaging = FirebaseMessaging.instance;
      final toestemming = await messaging.requestPermission();
      if (toestemming.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // iOS heeft eerst het APNs-token nodig; even wachten tot het er is.
      for (var i = 0; i < 10 && await messaging.getAPNSToken() == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final token = await messaging.getToken();
      if (token == null) return;
      _token = token;
      await _schrijf(token);

      await _verversing?.cancel();
      _verversing = messaging.onTokenRefresh.listen((nieuw) async {
        final oud = _token;
        _token = nieuw;
        await _schrijf(nieuw);
        if (oud != null && oud != nieuw) await _verwijder(oud);
      });
    } catch (e) {
      debugPrint('[push] aanmelden mislukt: $e');
    }
  }

  /// Haalt dit toestel uit de lijst (bij uitloggen).
  Future<void> stop() async {
    try {
      await _verversing?.cancel();
      _verversing = null;
      final token = _token ?? await FirebaseMessaging.instance.getToken();
      if (token != null) await _verwijder(token);
      _token = null;
    } catch (e) {
      debugPrint('[push] afmelden mislukt: $e');
    }
  }

  Future<void> _schrijf(String token) async {
    final medewerker = AuthService.instance.currentEmployee;
    if (medewerker == null || !FirebaseBootstrap.isSignedIn) return;
    final delen = medewerker.name.trim().split(RegExp(r'\s+'));
    await FirebaseFirestore.instance.collection(collectie).doc(token).set({
      'medewerkerId': medewerker.id,
      'naam': medewerker.name.trim(),
      'voornaam': delen.isEmpty ? '' : delen.first,
      'administratie': ApiConfig.environment.name,
      'platform': defaultTargetPlatform.name,
      'bijgewerktOp': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> _verwijder(String token) async {
    if (!FirebaseBootstrap.isSignedIn) return;
    await FirebaseFirestore.instance.collection(collectie).doc(token).delete();
  }
}
