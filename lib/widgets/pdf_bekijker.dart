import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show FontFeature;

import 'package:flutter/cupertino.dart';
import 'package:printing/printing.dart';

/// Moderne pdf-weergave in Cupertino-stijl: het hele document is één lange
/// baan van pagina's (kaarten op een rustige achtergrond) die je als geheel
/// kunt verschuiven en in- en uitzoomen (knijpen of dubbeltikken), met een
/// zwevende paginateller en knoppen voor delen en printen.
///
/// De pagina's worden met `printing` omgezet naar afbeeldingen (geen
/// Material-widgets nodig) en verschijnen één voor één tijdens het laden.
class PdfBekijker extends StatefulWidget {
  final Uint8List bytes;
  final String bestandsnaam;

  const PdfBekijker({
    super.key,
    required this.bytes,
    required this.bestandsnaam,
  });

  @override
  State<PdfBekijker> createState() => _PdfBekijkerState();
}

class _Pagina {
  final Uint8List png;
  final double verhouding; // breedte / hoogte
  const _Pagina(this.png, this.verhouding);
}

class _PdfBekijkerState extends State<PdfBekijker> {
  static const _marge = 16.0;
  static const _tussenruimte = 12.0;

  final _zoom = TransformationController();
  final _paginas = <_Pagina>[];
  StreamSubscription<PdfRaster>? _sub;
  bool _klaar = false;
  bool _fout = false;
  int _huidig = 0;
  double _breedte = 0;
  double _hoogteVenster = 0;
  Offset _dubbeltik = Offset.zero;

  static const _onderRuimte = 110.0;

  double _paginaHoogte(_Pagina p) => (_breedte - 2 * _marge) / p.verhouding;

  /// Totale hoogte van de baan (zonder zoom).
  double get _inhoudHoogte {
    var h = _marge;
    for (final p in _paginas) {
      h += _paginaHoogte(p) + _tussenruimte;
    }
    return h - _tussenruimte + _marge + _onderRuimte;
  }

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_bijBeweging);
    _laad();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _zoom.dispose();
    super.dispose();
  }

  void _laad() {
    _sub = Printing.raster(widget.bytes, dpi: 150).listen(
      (raster) async {
        try {
          final png = await raster.toPng();
          if (!mounted) return;
          setState(() {
            _paginas.add(_Pagina(png, raster.width / raster.height));
          });
        } catch (_) {
          if (mounted) setState(() => _fout = true);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _fout = true);
      },
      onDone: () {
        if (mounted) setState(() => _klaar = true);
      },
    );
  }

  void _bijBeweging() {
    if (_paginas.isEmpty || _breedte == 0) return;
    final m = _zoom.value;
    final schaal = m.getMaxScaleOnAxis();
    // Welk deel van de baan staat in het bovenste derde van het scherm?
    final kijk = (-m.getTranslation().y + _hoogteVenster / 3) / schaal;
    var y = _marge;
    var index = 0;
    for (var i = 0; i < _paginas.length; i++) {
      final h = _paginaHoogte(_paginas[i]);
      index = i;
      if (kijk < y + h + _tussenruimte / 2) break;
      y += h + _tussenruimte;
    }
    if (index != _huidig) setState(() => _huidig = index);
  }

  /// Dubbeltik: inzoomen op de tikplek, of terug naar de normale weergave.
  void _bijDubbeltik() {
    final huidig = _zoom.value.getMaxScaleOnAxis();
    final doel = huidig > 1.2 ? 1.0 : 2.5;
    final factor = doel / huidig;
    final p = _dubbeltik;
    final nieuw = Matrix4.identity()
      ..translate(p.dx, p.dy)
      ..scale(factor)
      ..translate(-p.dx, -p.dy);
    final m = nieuw.multiplied(_zoom.value);
    // Binnen de randen van het document houden.
    final schaal = m.getMaxScaleOnAxis();
    final minX = _breedte - _breedte * schaal;
    final minY = _hoogteVenster - _inhoudHoogte * schaal;
    final t = m.getTranslation();
    final x = schaal <= 1.001 ? 0.0 : t.x.clamp(minX, 0.0);
    final y = (minY > 0 ? 0.0 : t.y.clamp(minY, 0.0));
    m.setTranslationRaw(x, y, 0);
    _zoom.value = m;
  }

  Future<void> _delen() async {
    await Printing.sharePdf(
      bytes: widget.bytes,
      filename: widget.bestandsnaam,
    );
  }

  Future<void> _print() async {
    await Printing.layoutPdf(
      name: widget.bestandsnaam,
      onLayout: (_) async => widget.bytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final donker = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final achtergrond = donker
        ? const Color(0xFF0B0B0C)
        : const Color(0xFFE9E9EE);

    return LayoutBuilder(
      builder: (context, c) {
        _breedte = c.maxWidth;
        _hoogteVenster = c.maxHeight;
        return Container(
          color: achtergrond,
          child: Stack(
            children: [
              if (_paginas.isEmpty && !_fout)
                const Center(child: CupertinoActivityIndicator(radius: 14))
              else if (_paginas.isEmpty && _fout)
                _Foutmelding(onDelen: _delen)
              else
                GestureDetector(
                  onDoubleTapDown: (d) => _dubbeltik = d.localPosition,
                  onDoubleTap: _bijDubbeltik,
                  child: InteractiveViewer(
                    transformationController: _zoom,
                    constrained: false,
                    minScale: 1,
                    maxScale: 5,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: _breedte,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          _marge,
                          _marge,
                          _marge,
                          _onderRuimte,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < _paginas.length; i++) ...[
                              if (i > 0) const SizedBox(height: _tussenruimte),
                              _PaginaKaart(
                                pagina: _paginas[i],
                                donker: donker,
                              ),
                            ],
                            if (!_klaar)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: CupertinoActivityIndicator(),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Paginateller
              if (_paginas.isNotEmpty)
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: _Pil(
                        child: Text(
                          _klaar
                              ? '${_huidig + 1} / ${_paginas.length}'
                              : '${_huidig + 1}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Zwevende acties
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: _Pil(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ActieKnop(
                          icoon: CupertinoIcons.share,
                          label: 'Delen',
                          onTap: _delen,
                        ),
                        Container(
                          width: 0.5,
                          height: 22,
                          color: CupertinoColors.white.withValues(alpha: 0.25),
                        ),
                        _ActieKnop(
                          icoon: CupertinoIcons.printer,
                          label: 'Print',
                          onTap: _print,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Eén pagina als kaart met schaduw.
class _PaginaKaart extends StatelessWidget {
  final _Pagina pagina;
  final bool donker;
  const _PaginaKaart({required this.pagina, required this.donker});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CupertinoColors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: CupertinoColors.black.withValues(alpha: donker ? 0.5 : 0.14),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: AspectRatio(
          aspectRatio: pagina.verhouding,
          child: Image.memory(
            pagina.png,
            fit: BoxFit.fill,
            gaplessPlayback: true,
          ),
        ),
      ),
    );
  }
}

/// Donkere, afgeronde pil voor de zwevende elementen.
class _Pil extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Pil({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xE61C1C1E),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: CupertinoColors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ActieKnop extends StatelessWidget {
  final IconData icoon;
  final String label;
  final VoidCallback onTap;
  const _ActieKnop({
    required this.icoon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icoon, size: 18, color: CupertinoColors.white),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: CupertinoColors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _Foutmelding extends StatelessWidget {
  final VoidCallback onDelen;
  const _Foutmelding({required this.onDelen});

  @override
  Widget build(BuildContext context) {
    final secundair = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle, size: 32, color: secundair),
            const SizedBox(height: 12),
            Text(
              'Deze pdf kan niet worden weergegeven.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: secundair),
            ),
            const SizedBox(height: 8),
            CupertinoButton(
              onPressed: onDelen,
              child: const Text('Delen / openen in andere app'),
            ),
          ],
        ),
      ),
    );
  }
}
