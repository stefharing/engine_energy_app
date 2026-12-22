/// Instellingen voor inloggen met een Microsoft-werkaccount (Entra ID) via
/// Firebase Auth.
class MicrosoftAuthConfig {
  /// Hoofdschakelaar. Staat deze uit, dan toont het inlogscherm geen
  /// Engine Energy-knop en geen Google-knop. Dan blijft alleen de
  /// monteurkeuze over, en die is er alleen in de testomgeving.
  static const enabled = true;

  /// De monteurkeuze (zonder wachtwoord) staat alleen in de testomgeving achter
  /// "Inloggen met een ander account". Deze schakelaar bepaalt of zo'n sessie, die geen
  /// Firebase-login heeft, een herstart van de app overleeft. Staat uit: na
  /// een herstart moet de monteur opnieuw inloggen.
  static const monteurSessieBewaren = false;

  /// Toont achter "Inloggen met een ander account" een Google-knop, voor
  /// medewerkers zonder Microsoft-werkaccount. Het Google-adres moet in Ridder aan de
  /// medewerker gekoppeld zijn, en (voor Firestore) op de toegestane lijst
  /// staan; zie `firestore.rules`. Vereist dat Google als aanmeldmethode is
  /// ingeschakeld in de Firebase-console.
  static const googleEnabled = true;

  /// Tenant-id (Directory ID) van Engine Energy in Microsoft Entra ID.
  /// Te vinden in het Azure-portaal bij de app-registratie. Hiermee kunnen
  /// alleen accounts uit deze organisatie inloggen.
  static const tenantId = '32cbb991-717f-468a-9d8d-31791fe94098';

  static bool get isConfigured =>
      tenantId.isNotEmpty && !tenantId.startsWith('VUL_HIER');
}
