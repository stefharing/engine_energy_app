import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kDebugMode, kReleaseMode;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_svg/flutter_svg.dart';

import '../core/api/api_client.dart';
import '../core/api/api_config.dart';
import '../core/auth/auth_service.dart';
import '../core/auth/employee.dart';
import '../core/auth/employee_repository.dart';
import '../core/auth/microsoft_auth_config.dart';
import '../core/firebase/firebase_bootstrap.dart';
import '../widgets/engine_logo.dart';

const _accentOrange = Color(0xFFFF6B2B);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  List<Employee>? _employees;
  Employee? _selected;
  // De medewerkerskeuze is er alleen als MicrosoftAuthConfig
  // .medewerkerskeuzeTonen aanstaat, of zolang Microsoft-login uitstaat.
  static bool get _toonMedewerkers =>
      MicrosoftAuthConfig.medewerkerskeuzeTonen ||
      !MicrosoftAuthConfig.enabled;
  bool _loadingEmployees = false;
  bool _submitting = false;
  String? _error;
  String? _msError;
  String? _bezig;

  @override
  void initState() {
    super.initState();
    if (_toonMedewerkers) _loadEmployees();
  }

  Future<void> _loadEmployees() async {
    setState(() {
      _loadingEmployees = true;
      _error = null;
    });
    try {
      final employees = await EmployeeRepository.instance.fetchFieldEngineers();
      if (!mounted) return;
      setState(() {
        _employees = employees;
        _loadingEmployees = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Kon monteurs niet ophalen. Probeer het opnieuw.';
        _loadingEmployees = false;
      });
    }
  }

  bool get _isTest => ApiConfig.environment == ApiEnvironment.test;

  /// Switches between the live and test administration. The mechanics
  /// differ per administration, so the picked one is cleared and the list
  /// reloaded from the newly selected environment.
  Future<void> _setTestEnvironment(bool test) async {
    await ApiClient.instance.useEnvironment(
      test ? ApiEnvironment.test : ApiEnvironment.live,
    );
    if (!mounted) return;
    setState(() => _selected = null);
    if (_toonMedewerkers) await _loadEmployees();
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
        'employeePickerVisible': _toonMedewerkers,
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

  Future<void> _pickEmployee() async {
    final employees = _employees;
    if (employees == null || employees.isEmpty) return;

    var index = _selected == null ? 0 : employees.indexOf(_selected!);
    if (index < 0) index = 0;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => Container(
        height: 280,
        color: CupertinoColors.systemBackground.resolveFrom(context),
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
                      setState(() => _selected = employees[index]);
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
                  scrollController: FixedExtentScrollController(
                    initialItem: index,
                  ),
                  itemExtent: 40,
                  onSelectedItemChanged: (i) => index = i,
                  children: [
                    for (final e in employees)
                      Center(
                        child: Text(e.name, style: const TextStyle(fontSize: 18)),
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

  Future<void> _submit() async {
    final employee = _selected;
    if (employee == null) {
      setState(() => _error = 'Selecteer eerst een monteur.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await AuthService.instance.login(employee);
      // On success AuthService.isLoggedInListenable flips to true; the root
      // widget listening to it swaps this screen out. Nothing to navigate
      // to here.
    } on LoginException catch (e) {
      setState(() {
        _error = switch (e.reason) {
          LoginFailureReason.invalidCredentials => 'Ongeldige inloggegevens.',
          LoginFailureReason.network =>
            'Geen verbinding met de server. Probeer het opnieuw.',
        };
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _loginWithMicrosoft() =>
      _loginMet('microsoft', AuthService.instance.loginWithMicrosoft);

  Future<void> _loginWithGoogle() =>
      _loginMet('google', AuthService.instance.loginWithGoogle);

  Future<void> _loginMet(String welke, Future<void> Function() inloggen) async {
    setState(() {
      _submitting = true;
      _bezig = welke;
      _msError = null;
    });
    try {
      await inloggen();
      // AuthService.isLoggedInListenable flips to true; the root widget
      // swaps this screen out.
    } on MicrosoftLoginException catch (e) {
      if (mounted) setState(() => _msError = e.message);
    } on LoginException catch (e) {
      if (mounted) {
        setState(() {
          _msError = switch (e.reason) {
            LoginFailureReason.invalidCredentials =>
              'Ridder weigerde de inlog. Neem contact op met kantoor.',
            LoginFailureReason.network =>
              'Geen verbinding met de server. Probeer het opnieuw.',
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _msError = 'Inloggen mislukt. Probeer het opnieuw.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _bezig = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = CupertinoColors.systemGrey4.resolveFrom(context);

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
                  enabled: !_submitting,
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
                        const Center(child: _TestBadge()),
                      ],
                      const SizedBox(height: 48),
                      if (_toonMedewerkers) ...[
                        SizedBox(height: MicrosoftAuthConfig.enabled ? 40 : 0),
                        Text(
                          MicrosoftAuthConfig.enabled
                              ? 'Ontwikkeling: kies een monteur'
                              : 'Kies je naam om in te loggen.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: CupertinoColors.tertiaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      if (_loadingEmployees)
                        const Center(child: CupertinoActivityIndicator())
                      else if (_employees == null || _employees!.isEmpty) ...[
                        Text(
                          _error ?? 'Geen monteurs gevonden.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: CupertinoColors.destructiveRed.resolveFrom(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                        CupertinoButton(
                          onPressed: _loadEmployees,
                          child: const Text('Opnieuw proberen'),
                        ),
                      ] else ...[
                        GestureDetector(
                          onTap: _pickEmployee,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              border: Border.all(color: borderColor),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _selected?.name ?? 'Selecteer een monteur',
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: _selected != null
                                          ? CupertinoColors.label.resolveFrom(context)
                                          : CupertinoColors.placeholderText
                                                .resolveFrom(context),
                                    ),
                                  ),
                                ),
                                Icon(
                                  CupertinoIcons.chevron_down,
                                  size: 18,
                                  color: CupertinoColors.secondaryLabel.resolveFrom(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: TextStyle(
                              color: CupertinoColors.destructiveRed.resolveFrom(context),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        CupertinoButton(
                          color: _accentOrange,
                          onPressed: _submitting ? null : _submit,
                          child: _submitting
                              ? const CupertinoActivityIndicator(
                                  color: CupertinoColors.white,
                                )
                              : const Text(
                                  'Inloggen',
                                  style: TextStyle(color: CupertinoColors.white),
                                ),
                        ),
                      ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (MicrosoftAuthConfig.enabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_msError != null) ...[
                      Text(
                        _msError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: CupertinoColors.destructiveRed.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _LoginOptieKnop(
                      icoon: SvgPicture.string(_microsoftLogoSvg, width: 22),
                      titel: 'Engine Energy-account',
                      subtitel: 'Inloggen met Microsoft',
                      achtergrond: const CupertinoDynamicColor.withBrightness(
                        color: Color(0xFF1C1C1E),
                        darkColor: Color(0xFF2C2C2E),
                      ).resolveFrom(context),
                      voorgrond: const Color(0xFFFFFFFF),
                      subkleur: const Color(0xFFC7C7CC),
                      chevron: true,
                      bezig: _bezig == 'microsoft',
                      onPressed: _submitting ? null : _loginWithMicrosoft,
                    ),
                    if (MicrosoftAuthConfig.googleEnabled) ...[
                      const SizedBox(height: 12),
                      _LoginOptieKnop(
                        icoon: SvgPicture.string(_googleLogoSvg, width: 22),
                        titel: 'Google-account',
                        subtitel: 'Inloggen met Google',
                        achtergrond: CupertinoColors.systemBackground
                            .resolveFrom(context),
                        voorgrond: CupertinoColors.label.resolveFrom(context),
                        subkleur: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                        randkleur: CupertinoColors.systemGrey4.resolveFrom(
                          context,
                        ),
                        bezig: _bezig == 'google',
                        onPressed: _submitting ? null : _loginWithGoogle,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _microsoftLogoSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20">'
    '<rect x="1" y="1" width="8.5" height="8.5" fill="#F25022"/>'
    '<rect x="10.5" y="1" width="8.5" height="8.5" fill="#7FBA00"/>'
    '<rect x="1" y="10.5" width="8.5" height="8.5" fill="#00A4EF"/>'
    '<rect x="10.5" y="10.5" width="8.5" height="8.5" fill="#FFB900"/></svg>';

const _googleLogoSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path fill="#4285F4" d="M23.5 12.27c0-.79-.07-1.54-.19-2.27H12v4.51h6.47c-.29 1.48-1.14 2.73-2.4 3.58v3h3.86c2.26-2.09 3.57-5.17 3.57-8.82z"/>'
    '<path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.86-3c-1.08.72-2.45 1.16-4.07 1.16-3.13 0-5.78-2.11-6.73-4.96H1.29v3.09C3.26 21.3 7.31 24 12 24z"/>'
    '<path fill="#FBBC05" d="M5.27 14.29c-.25-.72-.38-1.49-.38-2.29s.14-1.57.38-2.29V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.98-3.09z"/>'
    '<path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.98 3.09C6.22 6.86 8.87 4.75 12 4.75z"/></svg>';

/// Grote inlogknop met merklogo, titel en een kleine toelichting.
class _LoginOptieKnop extends StatelessWidget {
  const _LoginOptieKnop({
    required this.icoon,
    required this.titel,
    required this.subtitel,
    required this.achtergrond,
    required this.voorgrond,
    required this.subkleur,
    required this.onPressed,
    this.randkleur,
    this.chevron = false,
    this.bezig = false,
  });

  final Widget icoon;
  final String titel;
  final String subtitel;
  final Color achtergrond;
  final Color voorgrond;
  final Color subkleur;
  final Color? randkleur;
  final bool chevron;
  final bool bezig;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: '$titel, $subtitel',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Opacity(
          opacity: onPressed == null && !bezig ? 0.5 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            decoration: BoxDecoration(
              color: achtergrond,
              borderRadius: BorderRadius.circular(18),
              border: randkleur == null
                  ? null
                  : Border.all(color: randkleur!, width: 1.5),
            ),
            child: Row(
              children: [
                SizedBox(width: 22, height: 22, child: icoon),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        titel,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: voorgrond,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitel,
                        style: TextStyle(fontSize: 12, color: subkleur),
                      ),
                    ],
                  ),
                ),
                if (bezig)
                  CupertinoActivityIndicator(color: voorgrond)
                else if (chevron)
                  Icon(CupertinoIcons.chevron_right, size: 18, color: voorgrond),
              ],
            ),
          ),
        ),
      ),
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
            activeTrackColor: _accentOrange,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

/// Makes it obvious the app is pointed at the test administration.
class _TestBadge extends StatelessWidget {
  const _TestBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _accentOrange.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'TESTOMGEVING · ${ApiConfig.administrationId}',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: _accentOrange,
        ),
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
                    color: _accentOrange,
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
