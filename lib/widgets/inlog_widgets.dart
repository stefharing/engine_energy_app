import 'package:flutter/cupertino.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/api/api_config.dart';
import '../core/auth/auth_service.dart';
import '../core/firebase/firebase_bootstrap.dart';

const inlogOranje = Color(0xFFFF6B2B);
const inlogZwart = Color(0xFF0B0B0C);
const inlogGrijs = Color(0xFFB4B4BA);

/// De inlogschermen zijn altijd donker, ook als het toestel licht staat.
class InlogThema extends StatelessWidget {
  const InlogThema({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CupertinoTheme(
      data: CupertinoTheme.of(context).copyWith(brightness: Brightness.dark),
      child: child,
    );
  }
}

/// Zwarte mesh gradient met een subtiele oranje gloed: een paar grote, zachte
/// kleurvlekken die in elkaar overlopen.
class InlogAchtergrond extends StatelessWidget {
  const InlogAchtergrond({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(painter: _MeshPainter(), size: Size.infinite),
  );
}

class _MeshPainter extends CustomPainter {
  const _MeshPainter();

  /// Midden en straal als deel van breedte en hoogte, en de kleur.
  static const _vlekken = [
    (Offset(0.05, 0.02), Size(0.95, 0.42), Color(0xB3242429)),
    (Offset(1.05, 0.16), Size(1.00, 0.40), Color(0x38FF7A00)),
    (Offset(0.62, 0.34), Size(0.70, 0.22), Color(0x80101012)),
    (Offset(-0.10, 0.60), Size(0.90, 0.34), Color(0x2BC24A00)),
    (Offset(0.95, 0.72), Size(0.85, 0.34), Color(0x99202025)),
    (Offset(0.30, 1.02), Size(1.10, 0.30), Color(0xCC060607)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(inlogZwart, BlendMode.src);
    for (final (midden, straal, kleur) in _vlekken) {
      canvas.save();
      canvas.translate(midden.dx * size.width, midden.dy * size.height);
      canvas.scale(straal.width * size.width, straal.height * size.height);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            // Vloeiend uitlopend, zonder zichtbare rand.
            colors: [
              for (final deel in const [1.0, 0.84, 0.5, 0.16, 0.0])
                kleur.withValues(alpha: kleur.a * deel),
            ],
            stops: const [0, 0.25, 0.5, 0.75, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MeshPainter oldDelegate) => false;
}

/// Het E-beeldmerk: oranje bovenkant, met een vrij te kiezen kleur voor de
/// rest van de letter.
class EngineE extends StatelessWidget {
  const EngineE({super.key, required this.hoogte, required this.onderkant});

  final double hoogte;
  final Color onderkant;

  @override
  Widget build(BuildContext context) {
    final kleur = (onderkant.toARGB32() & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="367 434 1198 1064">'
      '<path fill="#FF9200" d="M575 759 636 543C655 479 713 434 783 434H1565'
      'L1470 765 940 761Z"/>'
      '<path fill="#$kleur" d="M575 759H940L889 945H1419L1368 1128H837L787 '
      '1309H1316L1263 1498H367Z"/></svg>',
      height: hoogte,
    );
  }
}

/// Voert [inloggen] uit en vertaalt een fout naar een leesbare melding.
/// Geeft `null` terug als het inloggen is gelukt.
Future<String?> probeerInloggen(Future<void> Function() inloggen) async {
  try {
    await inloggen();
    return null;
  } on MicrosoftLoginException catch (e) {
    return e.message;
  } on LoginException catch (e) {
    return switch (e.reason) {
      LoginFailureReason.invalidCredentials =>
        'Ridder weigerde de inlog. Neem contact op met kantoor.',
      LoginFailureReason.network =>
        'Geen verbinding met de server. Probeer het opnieuw.',
    };
  } catch (_) {
    return 'Inloggen mislukt. Probeer het opnieuw.';
  }
}

/// Volledig ronde zijkanten, ongeacht de hoogte van de knop.
const inlogRonding = BorderRadius.all(Radius.circular(999));

/// Brede inlogknop: icoon en tekst gecentreerd, met een laadindicator zolang
/// [bezig] waar is.
class InlogKnop extends StatelessWidget {
  const InlogKnop({
    super.key,
    required this.tekst,
    required this.achtergrond,
    required this.voorgrond,
    required this.onPressed,
    this.icoon,
    this.randkleur,
    this.bezig = false,
  });

  final String tekst;
  final Widget? icoon;
  final Color achtergrond;
  final Color voorgrond;
  final Color? randkleur;
  final bool bezig;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final actief = onPressed != null;
    return Semantics(
      button: true,
      enabled: actief,
      label: tekst,
      onTap: onPressed,
      excludeSemantics: true,
      child: Opacity(
        opacity: actief || bezig ? 1 : 0.5,
        child: Container(
          decoration: BoxDecoration(
            color: achtergrond,
            borderRadius: inlogRonding,
            border: randkleur == null
                ? null
                : Border.all(color: randkleur!, width: 1.5),
          ),
          child: CupertinoButton(
            minimumSize: const Size.fromHeight(58),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            borderRadius: inlogRonding,
            onPressed: onPressed,
            child: bezig
                ? CupertinoActivityIndicator(color: voorgrond)
                // Op smalle schermen iets kleiner in plaats van afgekapt.
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icoon != null) ...[
                          icoon!,
                          const SizedBox(width: 12),
                        ],
                        Text(
                          tekst,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: voorgrond,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Foutmelding onder of boven een inlogknop.
class InlogFout extends StatelessWidget {
  const InlogFout(this.melding, {super.key});

  final String melding;

  @override
  Widget build(BuildContext context) {
    return Text(
      melding,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 14,
        color: CupertinoColors.destructiveRed.resolveFrom(context),
      ),
    );
  }
}

/// Makes it obvious the app is pointed at the test administration.
class TestBadge extends StatelessWidget {
  const TestBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: inlogOranje.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'TESTOMGEVING · ${ApiConfig.administrationId}',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: inlogOranje,
        ),
      ),
    );
  }
}
