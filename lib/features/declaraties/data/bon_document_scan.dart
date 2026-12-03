import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// De documentscanner van iOS (VisionKit, dezelfde als in Notities): herkent
/// het papier, drukt automatisch af en knipt het recht uit.
class BonDocumentScan {
  /// Opent de scanner. Geeft de uitgeknipte pagina's (in volgorde van
  /// scannen) terug, of `null` als de monteur annuleert.
  static Future<List<String>?> scan({int maxDelen = 6}) async {
    final result = await CunningDocumentScanner.scanDocuments(
      noOfPages: maxDelen,
    );
    if (result == null || result.images.isEmpty) return null;
    return List<String>.from(result.images);
  }

  /// Zet de gescande delen onder elkaar tot één jpg (zodat een declaratie
  /// één foto houdt). Bij één deel wordt dat deel zelf teruggegeven.
  static Future<String> samenvoegen(List<String> paden) async {
    if (paden.length == 1) return paden.first;
    final dir = await getTemporaryDirectory();
    final doel =
        '${dir.path}/bon_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final bytes = await compute(_voegSamen, paden);
    await File(doel).writeAsBytes(bytes, flush: true);
    return doel;
  }

  static List<int> _voegSamen(List<String> paden) {
    final delen = <img.Image>[];
    for (final p in paden) {
      final d = img.decodeImage(File(p).readAsBytesSync());
      if (d != null) delen.add(d);
    }
    if (delen.isEmpty) return const [];
    // Gelijke breedte (maximaal 1400 px), zodat de tekst leesbaar blijft.
    final breedte = delen.map((d) => d.width).reduce((a, b) => a > b ? a : b);
    final doelBreedte = breedte > 1400 ? 1400 : breedte;
    final geschaald = [
      for (final d in delen)
        d.width == doelBreedte ? d : img.copyResize(d, width: doelBreedte),
    ];
    final hoogte = geschaald.fold<int>(0, (a, d) => a + d.height);
    final uit = img.Image(width: doelBreedte, height: hoogte);
    img.fill(uit, color: img.ColorRgb8(255, 255, 255));
    var y = 0;
    for (final d in geschaald) {
      img.compositeImage(uit, d, dstX: 0, dstY: y);
      y += d.height;
    }
    return img.encodeJpg(uit, quality: 88);
  }
}
