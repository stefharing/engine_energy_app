import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_config.dart';
import '../../../core/auth/auth_service.dart';
import '../models/job_order.dart';

/// De testbon: een gemockte servicebon die alleen in de testomgeving bovenaan
/// "Bonnen" staat, om de hele app mee uit te proberen (uren, km, materiaal,
/// handtekening, rapport, declaraties, afronden) **zonder dat er iets naar
/// Ridder of de gedeelde Firestore-opslag gaat**.
///
/// De bon bestaat niet in Ridder. Alles wat met zijn [id] te maken heeft
/// blijft op het toestel:
/// * leesaanroepen naar Ridder krijgen een voorbeeldantwoord en schrijf-
///   aanroepen een nepsucces (zie `TestBonInterceptor`);
/// * synchronisatie met Firestore wordt overgeslagen;
/// * "versturen" en "afronden" slaan het versturen naar Ridder over, maar
///   zetten de kaarten wel op verstuurd.
class TestBon {
  TestBon._();

  /// Herkenbaar nummer dat niet in Ridder voorkomt. Numeriek, omdat de app
  /// bon-id's op meerdere plekken als getal leest.
  static const id = '900000001';

  /// Nep-afspraakactie van de testbon (zie [order]).
  static const actieId = 900000011;

  static bool isTestBon(String? orderId) => orderId == id;

  /// Alleen in de testomgeving beschikbaar.
  static bool get beschikbaar => ApiConfig.environment == ApiEnvironment.test;

  /// De bon zoals hij in de lijst staat, met de ingelogde monteur erop.
  static ServiceOrder order() {
    final nu = DateTime.now();
    final start = DateTime(nu.year, nu.month, nu.day, 8);
    final ik = AuthService.instance.currentEmployee;
    final monteur = ik == null
        ? null
        : ServicePerson(id: ik.id, name: ik.name);
    return ServiceOrder(
      id: id,
      recordTag: 'TESTBON',
      orderNumber: '900001',
      description: 'Testbon: oefenen zonder gevolgen',
      startDate: start,
      endTime: start.add(const Duration(hours: 8)),
      deliveryDate: null,
      workflowState: 'Gepland',
      mechanic: monteur,
      assignedMechanics: [?monteur],
      appointmentActionIds: const {actieId},
      serviceObjectTag: 'TST-001',
      serviceObjectDescription: 'Voorbeeldmachine (test)',
      serviceType: 'Service en onderhoud',
      location: 'Teststraat 1, 1234 AB Teststad',
      relationName: 'Testklant B.V.',
    );
  }

  /// Voorbeeldonderdelen op de bon, in dezelfde vorm als
  /// `/production/joborderdetails`.
  static List<Map<String, dynamic>> onderdelen() => [
    for (final (i, o) in const [
      ('TEST-FILTER', 'Oliefilter (test)', 2),
      ('TEST-PAKKING', 'Pakking set (test)', 1),
      ('TEST-OLIE', 'Motorolie 5W-30, 5 liter (test)', 3),
    ].indexed)
      {
        'id': 900001100 + i,
        'joborderdetailitem': {'id': 900001100 + i},
        'item': {'id': 900001200 + i, 'code': o.$1, 'description': o.$2},
        'description': o.$2,
        'quantity': o.$3,
        'totalquantity': o.$3,
      },
  ];

  /// Voorbeelddocumenten van de testbon, in dezelfde vorm als
  /// `/production/joborders/{id}/documents`. De id's bevatten [id], zodat de
  /// aanroepen door de interceptor worden afgevangen.
  static List<Map<String, dynamic>> documenten() {
    final nu = DateTime.now().toIso8601String().substring(0, 10);
    return [
      {
        'id': 9000000011,
        'name': 'Werkinstructie testbon',
        'description': 'Werkinstructie testbon',
        'extension': 'pdf',
        'datecreated': nu,
        'workinstruction': true,
      },
      {
        'id': 9000000012,
        'name': 'Tekening voorbeeldmachine',
        'description': 'Tekening voorbeeldmachine',
        'extension': 'pdf',
        'datecreated': nu,
        'workinstruction': false,
      },
    ];
  }

  /// Een klein pdf-bestand dat als inhoud van elk testdocument dient.
  static List<int> voorbeeldPdf() => utf8.encode(_pdf);

  static const _pdf = '%PDF-1.4\n1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n4 0 obj\n<< /Length 142 >>\nstream\nBT /F1 24 Tf 60 760 Td (Testdocument) Tj 0 -36 Td /F1 14 Tf (Dit document hoort bij de testbon.) Tj 0 -22 Td (Het staat niet in Ridder.) Tj ET\nendstream\nendobj\n5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\nxref\n0 6\n0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000241 00000 n \n0000000434 00000 n \ntrailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n504\n%%EOF\n';

  /// Wist alles wat op dit toestel bij de testbon hoort, zodat je weer met
  /// een schone bon begint (uren, materiaal, handtekening, rapport, vinkjes).
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().toList()) {
      if (k.contains(id)) await prefs.remove(k);
    }
    try {
      final root = await getApplicationDocumentsDirectory();
      final dir = Directory('${root.path}/work_reports/$id');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
