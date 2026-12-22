import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kDebugMode, kReleaseMode;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_svg/flutter_svg.dart';

import '../core/api/api_client.dart';
import '../core/api/api_config.dart';
import '../core/auth/auth_service.dart';
import '../core/auth/microsoft_auth_config.dart';
import '../core/firebase/firebase_bootstrap.dart';
import '../widgets/engine_logo.dart';
import '../widgets/inlog_widgets.dart';
import 'ander_account_screen.dart';

/// Inlogscherm met één hoofdknop voor het Engine Energy-account (Microsoft).
/// Andere manieren van inloggen staan op [AnderAccountScreen].
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _bezig = false;
  String? _fout;

  bool get _isTest => ApiConfig.environment == ApiEnvironment.test;

  /// Switches between the live and test administration.
  Future<void> _setTestEnvironment(bool test) async {
    await ApiClient.instance.useEnvironment(
      test ? ApiEnvironment.test : ApiEnvironment.live,
    );
    if (mounted) setState(() {});
  }

  /// Toont app-diagnose als ruwe JSON, om te kopiëren en te delen bij een
  /// probleem. Bevat bewust geen sleutels of wachtwoorden.
  void _toonDebug() {
    final nu = DateTime.now();
    final media = MediaQuery.of(context);
    final diagnose = <String, dynamic>{
      'generatedAt': nu.toIso8601String(),
      'app': {
        'name': 'Engine Energy Service',
        'version': '1.0.0',
        'build': 0,
        'mode': kReleaseMode ? 'release' : (kDebugMode ? 'debug' : 'profile'),
        'note': 'dummywaarden; versie en build worden later ingevuld',
      },
      'device': {
        'platform': defaultTargetPlatform.name,
        'locale': Localizations.localeOf(context).toLanguageTag(),
        'timezone': nu.timeZoneName,
        'utcOffsetMinutes': nu.timeZoneOffset.inMinutes,
        'screen': {
          'width': media.size.width.round(),
          'height': media.size.height.round(),
          'pixelRatio': media.devicePixelRatio,
        },
        'textScale': media.textScaler.scale(1),
        'darkMode':
            CupertinoTheme.brightnessOf(context) == Brightness.dark,
      },
      'environment': {
        'name': ApiConfig.environment.name,
        'tenant': ApiConfig.tenantId,
        'administration': ApiConfig.administrationId,
        'baseUrl': ApiConfig.baseUrl,
      },
      'auth': {
        'loggedIn': AuthService.instance.isLoggedIn,
        'microsoftEnabled': MicrosoftAuthConfig.enabled,
        'googleEnabled': MicrosoftAuthConfig.googleEnabled,
        'employeePickerVisible': true,
        'firebaseReady': FirebaseBootstrap.isReady,
        'firebaseSignedIn': FirebaseBootstrap.isSignedIn,
      },
      'network': {
        'connection': 'wifi',
        'ridderReachable': true,
        'lastPingMs': 142,
        'lastRequest': '/ServiceRemote/login',
        'lastStatus': 200,
      },
      'sync': {
        'pendingHourCards': 0,
        'pendingPhotos': 0,
        'lastSuccessfulSync': nu
            .subtract(const Duration(minutes: 12))
            .toIso8601String(),
        'firestoreOffline': false,
      },
      'storage': {
        'credentialsStored': true,
        'localDrafts': 3,
        'cacheSizeMb': 18.4,
      },
      'errors': [
        {
          'time': nu.subtract(const Duration(hours: 2)).toIso8601String(),
          'where': 'HoursSyncService.push',
          'message': 'SocketException: Failed host lookup (voorbeeld)',
        },
      ],
    };
    final tekst = const JsonEncoder.withIndent('  ').convert(diagnose);
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => _DebugSheet(tekst: tekst),
    );
  }

  Future<void> _inloggen() async {
    setState(() {
      _bezig = true;
      _fout = null;
    });
    // Bij succes springt AuthService.isLoggedInListenable op true en vervangt
    // de root-widget dit scherm.
    final fout = await probeerInloggen(AuthService.instance.loginWithMicrosoft);
    if (!mounted) return;
    setState(() {
      _bezig = false;
      _fout = fout;
    });
  }

  void _openAnderAccount() {
    setState(() => _fout = null);
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => const AnderAccountScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;

    return CupertinoPageScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 8),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(44, 44),
                    onPressed: _toonDebug,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.ant,
                          size: 16,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Debug',
                          style: TextStyle(
                            fontSize: 14,
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                _EnvironmentToggle(
                  isTest: _isTest,
                  enabled: !_bezig,
                  onChanged: _setTestEnvironment,
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: EngineLogo(height: 64)),
                      if (_isTest) ...[
                        const SizedBox(height: 12),
                        const Center(child: TestBadge()),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_fout != null) ...[
                    InlogFout(_fout!),
                    const SizedBox(height: 14),
                  ],
                  if (MicrosoftAuthConfig.enabled) ...[
                    InlogKnop(
                      tekst: 'Inloggen met Engine Energy account',
                      icoon: const _EIcoon(),
                      achtergrond: isDark
                          ? CupertinoColors.white
                          : CupertinoColors.black,
                      voorgrond: isDark
                          ? CupertinoColors.black
                          : CupertinoColors.white,
                      bezig: _bezig,
                      onPressed: _bezig ? null : _inloggen,
                    ),
                    const SizedBox(height: 12),
                  ],
                  CupertinoButton(
                    onPressed: _bezig ? null : _openAnderAccount,
                    child: Text(
                      'Inloggen met een ander account',
                      style: TextStyle(
                        fontSize: 15,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                        decoration: TextDecoration.underline,
                        decorationColor: CupertinoColors.secondaryLabel
                            .resolveFrom(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Het E-beeldmerk uit het app-icoon, op een eigen zwart vlak zodat het ook op
/// de witte knop (donkere modus) herkenbaar blijft.
class _EIcoon extends StatelessWidget {
  const _EIcoon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: CupertinoColors.black,
        borderRadius: BorderRadius.circular(7),
      ),
      child: SvgPicture.asset('assets/images/EngineEnergyIcon_E.svg'),
    );
  }
}

/// "Testomgeving" + switch, top right of the login screen.
class _EnvironmentToggle extends StatelessWidget {
  final bool isTest;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _EnvironmentToggle({
    required this.isTest,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Testomgeving',
            style: TextStyle(
              fontSize: 14,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
          const SizedBox(width: 8),
          CupertinoSwitch(
            value: isTest,
            activeTrackColor: inlogOranje,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

/// Sheet met de app-diagnose als ruwe JSON, met knoppen om te kopiëren en te
/// sluiten.
class _DebugSheet extends StatefulWidget {
  const _DebugSheet({required this.tekst});
  final String tekst;

  @override
  State<_DebugSheet> createState() => _DebugSheetState();
}

class _DebugSheetState extends State<_DebugSheet> {
  bool _gekopieerd = false;
  late final _tekstCtrl = TextEditingController(text: widget.tekst);

  @override
  void dispose() {
    _tekstCtrl.dispose();
    super.dispose();
  }

  Future<void> _kopieer() async {
    await Clipboard.setData(ClipboardData(text: widget.tekst));
    if (!mounted) return;
    setState(() => _gekopieerd = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _gekopieerd = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final hoogte = MediaQuery.of(context).size.height * 0.85;
    final vlak = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
    return Container(
      height: hoogte,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      decoration: BoxDecoration(
        color: CupertinoColors.systemBackground.resolveFrom(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: CupertinoColors.systemGrey4.resolveFrom(context),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const Text(
              'App-diagnose',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Stuur dit mee als je een probleem meldt.',
              style: TextStyle(
                fontSize: 13,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: vlak,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CupertinoScrollbar(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: CupertinoTextField(
                      controller: _tekstCtrl,
                      readOnly: true,
                      maxLines: null,
                      padding: EdgeInsets.zero,
                      decoration: null,
                      style: TextStyle(
                        fontFamily: 'Menlo',
                        fontFamilyFallback: const ['Courier', 'monospace'],
                        fontSize: 12,
                        height: 1.4,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton(
                    color: CupertinoColors.systemGrey5.resolveFrom(context),
                    borderRadius: BorderRadius.circular(14),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Sluiten',
                      style: TextStyle(
                        color: CupertinoColors.label.resolveFrom(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CupertinoButton(
                    color: inlogOranje,
                    borderRadius: BorderRadius.circular(14),
                    onPressed: _kopieer,
                    child: Text(
                      _gekopieerd ? 'Gekopieerd' : 'Kopiëren',
                      style: const TextStyle(
                        color: CupertinoColors.black,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
