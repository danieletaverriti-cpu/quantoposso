import '../data/models.dart';

/// Protegge lo stato dell'abbonamento Pro quando si ripristina un backup.
///
/// Il file di backup e' un normale JSON modificabile da chiunque: se il
/// ripristino sovrascrivesse anche i campi Pro, basterebbe cambiare la
/// scadenza nel file per avere il Pro per sempre. Quindi dal backup si
/// riprendono tutte le impostazioni TRANNE quelle dell'abbonamento, che
/// restano quelle gia presenti sul dispositivo (decise dallo store).
class ProGuard {
  static SettingsModel keepCurrentPro({
    required SettingsModel imported,
    required SettingsModel current,
  }) {
    return imported.copyWith(
      isProUnlocked: current.isProUnlocked,
      proPlan: current.proPlan,
      clearProPlan: current.proPlan == null,
      proExpiryDateIso: current.proExpiryDateIso,
      clearProExpiryDateIso: current.proExpiryDateIso == null,
      proUnlocked: current.proUnlocked,
      // La prova gia usata non si "libera" dal backup; se il backup dice che
      // era stata usata, resta usata.
      proTrialUsed: current.proTrialUsed || imported.proTrialUsed,
    );
  }
}
