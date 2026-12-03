import 'package:flutter/cupertino.dart';

/// Icoon, kleur en naam van een soort urenblok.
class UrenBlokOpmaak {
  const UrenBlokOpmaak(this.icoon, this.kleur, this.titel);
  final IconData icoon;
  final Color kleur;
  final String titel;
}

/// 150 → "2u 30m", 120 → "2u".
String urenBlokDuurTekst(int minuten) {
  final h = minuten ~/ 60;
  final m = minuten % 60;
  return m == 0 ? '${h}u' : '${h}u ${m}m';
}

/// Eén urenblok (uren, kilometers, overnachting, ...): zo ziet het eruit in
/// zowel het bonscherm (Uren & KM) als in "Mijn uren". Tik opent het
/// aanpassen, naar links vegen verwijdert. Een [vergrendeld] blok (al
/// verstuurd of verwerkt) is grijs en kan niet worden aangepast.
class UrenBlok extends StatelessWidget {
  const UrenBlok({
    super.key,
    required this.icoon,
    required this.kleur,
    required this.titel,
    required this.waarde,
    this.memo,
    this.vergrendeld = false,
    this.badge,
    this.onTap,
    this.onVerwijder,
    this.bevestigVerwijderen,
  });

  final IconData icoon;
  final Color kleur;
  final String titel;
  final String waarde;
  final String? memo;

  /// Grijs en niet aanpasbaar of verwijderbaar.
  final bool vergrendeld;

  /// Klein label naast de titel, bijvoorbeeld "Verzonden".
  final String? badge;

  /// Tik om aan te passen; `null` = niet klikbaar.
  final VoidCallback? onTap;

  /// Veeg naar links om te verwijderen; `null` = niet verwijderbaar.
  final VoidCallback? onVerwijder;

  /// Optioneel: vraag eerst bevestiging; `false` laat het blok staan.
  final Future<bool> Function()? bevestigVerwijderen;

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final borderColor = isDark
        ? const Color(0xFF38383A)
        : const Color(0xFFE5E5EA);
    final mutedFg = CupertinoColors.tertiaryLabel.resolveFrom(context);
    final cardBg = vergrendeld
        ? (isDark ? const Color(0xFF232324) : const Color(0xFFF2F2F7))
        : (isDark ? const Color(0xFF1C1C1E) : CupertinoColors.systemBackground);
    final iconBg = vergrendeld
        ? mutedFg.withValues(alpha: 0.15)
        : kleur.withValues(alpha: 0.14);
    final iconFg = vergrendeld ? mutedFg : kleur;
    final titleFg = vergrendeld
        ? CupertinoColors.secondaryLabel.resolveFrom(context)
        : CupertinoColors.label.resolveFrom(context);
    final durationFg = vergrendeld ? mutedFg : kleur;

    final kaart = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              vergrendeld ? CupertinoIcons.checkmark_alt : icoon,
              size: 16,
              color: iconFg,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        titel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: titleFg,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: mutedFg.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (memo != null && memo!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    memo!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: vergrendeld
                          ? mutedFg
                          : CupertinoColors.secondaryLabel.resolveFrom(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            waarde,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: durationFg,
            ),
          ),
        ],
      ),
    );

    final inhoud = onTap == null || vergrendeld
        ? kaart
        : GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: kaart,
          );

    if (vergrendeld || onVerwijder == null) return inhoud;

    return Dismissible(
      key: key ?? ValueKey('$titel|$waarde'),
      direction: DismissDirection.endToStart,
      confirmDismiss: bevestigVerwijderen == null
          ? null
          : (_) => bevestigVerwijderen!(),
      onDismissed: (_) => onVerwijder!(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: CupertinoColors.destructiveRed.resolveFrom(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(
          CupertinoIcons.delete_solid,
          color: CupertinoColors.white,
          size: 18,
        ),
      ),
      child: inhoud,
    );
  }
}
