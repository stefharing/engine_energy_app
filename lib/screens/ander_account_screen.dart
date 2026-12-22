import 'package:flutter/cupertino.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/api/api_config.dart';
import '../core/auth/auth_service.dart';
import '../core/auth/employee.dart';
import '../core/auth/employee_repository.dart';
import '../core/auth/microsoft_auth_config.dart';
import '../widgets/inlog_widgets.dart';

enum _Methode { google, monteur }

/// Inloggen zonder Engine Energy-account: met Google, of (alleen in de
/// testomgeving) door een monteur uit de lijst te kiezen. Bereikbaar via de link onderaan het inlogscherm.
class AnderAccountScreen extends StatefulWidget {
  const AnderAccountScreen({super.key});

  @override
  State<AnderAccountScreen> createState() => _AnderAccountScreenState();
}

class _AnderAccountScreenState extends State<AnderAccountScreen> {
  List<Employee> _monteurs = const [];
  Employee? _gekozen;
  bool _laden = true;
  bool _laadFout = false;

  /// De inlogmethode die nu loopt; `null` als er niets loopt.
  _Methode? _bezig;

  /// De laatste foutmelding en bij welke methode die hoort.
  (_Methode, String)? _fout;

  static bool get _toonGoogle =>
      MicrosoftAuthConfig.enabled && MicrosoftAuthConfig.googleEnabled;

  /// De monteurkeuze vraagt geen wachtwoord en is er daarom alleen in de
  /// testomgeving, nooit in de live administratie.
  static bool get _toonMonteurs =>
      ApiConfig.environment == ApiEnvironment.test;

  @override
  void initState() {
    super.initState();
    if (_toonMonteurs) _laadMonteurs();
  }

  Future<void> _laadMonteurs() async {
    setState(() {
      _laden = true;
      _laadFout = false;
    });
    try {
      final monteurs = await EmployeeRepository.instance.fetchFieldEngineers();
      if (!mounted) return;
      setState(() {
        _monteurs = monteurs;
        _laden = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _laadFout = true;
        _laden = false;
      });
    }
  }

  Future<void> _logIn(
    _Methode methode,
    Future<void> Function() inloggen,
  ) async {
    setState(() {
      _bezig = methode;
      _fout = null;
    });
    final fout = await probeerInloggen(inloggen);
    if (!mounted) return;
    setState(() {
      _bezig = null;
      _fout = fout == null ? null : (methode, fout);
    });
    // De root-widget heeft het inlogscherm hieronder al vervangen; alleen deze
    // pagina ligt er nog overheen.
    if (fout == null && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _kiesMonteur() async {
    var index = _gekozen == null ? 0 : _monteurs.indexOf(_gekozen!);
    if (index < 0) index = 0;
    final controller = FixedExtentScrollController(initialItem: index);

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => Container(
        height: 280,
        color: CupertinoColors.systemBackground.resolveFrom(ctx),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Annuleren'),
                  ),
                  CupertinoButton(
                    onPressed: () {
                      setState(() => _gekozen = _monteurs[index]);
                      Navigator.of(ctx).pop();
                    },
                    child: const Text(
                      'Gereed',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoPicker(
                  scrollController: controller,
                  itemExtent: 40,
                  onSelectedItemChanged: (i) => index = i,
                  children: [
                    for (final m in _monteurs)
                      Center(
                        child: Text(
                          m.name,
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      InlogThema(child: Builder(builder: _inhoud));

  Widget _inhoud(BuildContext context) {
    final isTest = ApiConfig.environment == ApiEnvironment.test;
    return CupertinoPageScaffold(
      backgroundColor: inlogZwart,
      navigationBar: const CupertinoNavigationBar(
        backgroundColor: Color(0x00000000),
        automaticBackgroundVisibility: false,
        enableBackgroundFilterBlur: false,
        border: null,
        middle: Text('Ander account'),
        previousPageTitle: 'Terug',
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const InlogAchtergrond(),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: inlogMaxBreedte),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  children: [
                    if (isTest) ...[
                      const Center(child: TestBadge()),
                      const SizedBox(height: 24),
                    ],
                    if (_toonGoogle) ...[
                      InlogKnop(
                        tekst: 'Inloggen met Google',
                        icoon: SvgPicture.string(_googleLogoSvg, width: 22),
                        achtergrond: inlogZwart,
                        voorgrond: CupertinoColors.white,
                        randkleur: CupertinoColors.systemGrey4.resolveFrom(
                          context,
                        ),
                        bezig: _bezig == _Methode.google,
                        onPressed: _bezig != null
                            ? null
                            : () => _logIn(
                                _Methode.google,
                                AuthService.instance.loginWithGoogle,
                              ),
                      ),
                      if (_fout case (_Methode.google, final melding)) ...[
                        const SizedBox(height: 12),
                        InlogFout(melding),
                      ],
                    ],
                    if (_toonGoogle && _toonMonteurs) ...const [
                      SizedBox(height: 28),
                      _OfScheiding(),
                      SizedBox(height: 28),
                    ],
                    if (_toonMonteurs) ..._monteurBlok(context),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _monteurBlok(BuildContext context) {
    if (_laden) return const [Center(child: CupertinoActivityIndicator())];
    if (_monteurs.isEmpty) {
      return [
        InlogFout(
          _laadFout
              ? 'Kon monteurs niet ophalen. Probeer het opnieuw.'
              : 'Geen monteurs gevonden.',
        ),
        const SizedBox(height: 12),
        CupertinoButton(
          onPressed: _laadMonteurs,
          child: const Text('Opnieuw proberen'),
        ),
      ];
    }
    final gekozen = _gekozen;
    return [
      Container(
        decoration: BoxDecoration(
          color: inlogZwart,
          border: Border.all(
            color: CupertinoColors.systemGrey4.resolveFrom(context),
            width: 1.5,
          ),
          borderRadius: inlogRonding,
        ),
        child: CupertinoButton(
          minimumSize: const Size.fromHeight(58),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          onPressed: _bezig != null ? null : _kiesMonteur,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  gekozen?.name ?? 'Kies een monteur',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    color: gekozen != null
                        ? CupertinoColors.label.resolveFrom(context)
                        : CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
              ),
              Icon(
                CupertinoIcons.chevron_down,
                size: 18,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      InlogKnop(
        tekst: 'Inloggen als monteur',
        achtergrond: CupertinoColors.white,
        voorgrond: inlogZwart,
        bezig: _bezig == _Methode.monteur,
        onPressed: _bezig != null || gekozen == null
            ? null
            : () => _logIn(
                _Methode.monteur,
                () => AuthService.instance.login(gekozen),
              ),
      ),
      if (_fout case (_Methode.monteur, final melding)) ...[
        const SizedBox(height: 12),
        InlogFout(melding),
      ],
    ];
  }
}

/// Lijn met "of" in het midden, tussen de twee manieren van inloggen.
class _OfScheiding extends StatelessWidget {
  const _OfScheiding();

  @override
  Widget build(BuildContext context) {
    final lijn = Expanded(
      child: Container(
        height: 1,
        color: CupertinoColors.separator.resolveFrom(context),
      ),
    );
    return Row(
      children: [
        lijn,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'of',
            style: TextStyle(
              fontSize: 14,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
        ),
        lijn,
      ],
    );
  }
}

const _googleLogoSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path fill="#4285F4" d="M23.5 12.27c0-.79-.07-1.54-.19-2.27H12v4.51h6.47c-.29 1.48-1.14 2.73-2.4 3.58v3h3.86c2.26-2.09 3.57-5.17 3.57-8.82z"/>'
    '<path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.86-3c-1.08.72-2.45 1.16-4.07 1.16-3.13 0-5.78-2.11-6.73-4.96H1.29v3.09C3.26 21.3 7.31 24 12 24z"/>'
    '<path fill="#FBBC05" d="M5.27 14.29c-.25-.72-.38-1.49-.38-2.29s.14-1.57.38-2.29V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.98-3.09z"/>'
    '<path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.98 3.09C6.22 6.86 8.87 4.75 12 4.75z"/></svg>';
