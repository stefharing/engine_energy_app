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
            borderRadius: BorderRadius.circular(16),
            border: randkleur == null
                ? null
                : Border.all(color: randkleur!, width: 1.5),
          ),
          child: CupertinoButton(
            minimumSize: const Size.fromHeight(58),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            borderRadius: BorderRadius.circular(16),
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
