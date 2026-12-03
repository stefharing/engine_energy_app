import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    show InputImage;
import 'package:receipt_recognition/receipt_recognition.dart';

/// Wat uit een kassabon is gehaald. Alles is een voorstel: de monteur
/// controleert het in het formulier.
class BonGegevens {
  final double? totaal;
  final DateTime? datum;
  final String omschrijving;
  final int aantalRegels;

  const BonGegevens({
    this.totaal,
    this.datum,
    this.omschrijving = '',
    this.aantalRegels = 0,
  });

  bool get isLeeg => totaal == null && datum == null && omschrijving.isEmpty;
}

/// Leest bedrag, datum en winkel/omschrijving van een foto van een bon.
class ReceiptScan {
  static ReceiptOptions get opties => ReceiptOptions.fromLayeredJson({
    'extend': {
      'totalLabels': {
        'Totaal': 'Totaal',
        'Subtotaal': 'Subtotaal',
        'Te betalen': 'Te betalen',
        'Totaalbedrag': 'Totaalbedrag',
        'Pinbedrag': 'Pinbedrag',
        'Totaal incl': 'Totaal incl',
        'Totaal excl': 'Totaal excl',
      },
      'stopKeywords': ['Wisselgeld', 'Teruggave', 'Terug'],
    },
  });

  /// Scant een foto op schijf. Gooit bij een mislukte herkenning.
  static Future<BonGegevens> scanFoto(
    String pad, {
    bool somAlsReserve = true,
  }) async {
    final recognizer = ReceiptRecognizer(singleScan: true, options: opties);
    try {
      final receipt = await recognizer.processImage(
        InputImage.fromFilePath(pad),
      );
      return uitBon(receipt, somAlsReserve: somAlsReserve);
    } finally {
      await recognizer.close();
    }
  }

  /// Scant meerdere delen van één (lange) bon en voegt de uitkomsten samen:
  /// het totaal komt van het laatste deel waar een totaal op staat, datum en
  /// omschrijving van het eerste deel dat ze heeft. Een deel zonder totaal
  /// telt zijn regels niet op, want dat zou een deelsom opleveren.
  static Future<BonGegevens> scanFotos(List<String> paden) async {
    if (paden.length == 1) return scanFoto(paden.first);
    double? totaal;
    DateTime? datum;
    var omschrijving = '';
    var regels = 0;
    for (final pad in paden) {
      try {
        final g = await scanFoto(pad, somAlsReserve: false);
        if (g.totaal != null) totaal = g.totaal;
        datum ??= g.datum;
        if (omschrijving.isEmpty) omschrijving = g.omschrijving;
        regels += g.aantalRegels;
      } catch (_) {
        // Dit deel is niet te lezen; de andere delen kunnen nog wel.
      }
    }
    return BonGegevens(
      totaal: totaal,
      datum: datum,
      omschrijving: omschrijving,
      aantalRegels: regels,
    );
  }

  static BonGegevens uitBon(
    RecognizedReceipt receipt, {
    bool somAlsReserve = true,
  }) {
    double? totaal = receipt.total?.value;
    if (totaal == null && somAlsReserve && receipt.positions.isNotEmpty) {
      final som = receipt.positions.fold<double>(
        0,
        (a, b) => a + b.price.value,
      );
      if (som > 0) totaal = som;
    }
    return BonGegevens(
      totaal: totaal,
      datum: receipt.purchaseDate?.value,
      omschrijving: _omschrijving(receipt),
      aantalRegels: receipt.positions.length,
    );
  }

  static final _alleenCijfers = RegExp(r'^\d[\d\s.,€%\-]*$');

  static String _omschrijving(RecognizedReceipt receipt) {
    // 1. Winkelnaam uit gestructureerde herkenning
    final winkel = receipt.store?.value;
    if (winkel != null && winkel.isNotEmpty) return winkel;

    // 2. Productnamen uit herkende regels
    final producten = receipt.positions
        .map((p) => p.product.value.trim())
        .where((s) => s.length > 2)
        .take(2)
        .join(', ');
    if (producten.isNotEmpty) return producten;

    // 3. Eerste bruikbare tekstregel uit ruwe OCR-entiteiten
    return (receipt.entities ?? [])
        .whereType<RecognizedUnknown>()
        .map((e) => e.value.trim())
        .where((s) => s.length > 2 && !_alleenCijfers.hasMatch(s))
        .take(3)
        .join(', ');
  }
}
