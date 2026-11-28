import 'package:flutter_test/flutter_test.dart';
import 'package:quantoposso/data/models.dart';
import 'package:quantoposso/services/pro_guard.dart';

void main() {
  // Dispositivo con Pro mensile attivo, scadenza vera decisa dallo store.
  final attuale = const SettingsModel().copyWith(
    isProUnlocked: true,
    proPlan: 'monthly',
    proExpiryDateIso: DateTime(2026, 12, 20).toIso8601String(),
    monthlySaving: 300,
  );

  group('ProGuard.keepCurrentPro', () {
    test('un backup modificato a mano non allunga la scadenza', () {
      final truccato = attuale.copyWith(
        proPlan: 'yearly',
        proExpiryDateIso: DateTime(2099, 1, 1).toIso8601String(),
      );

      final r = ProGuard.keepCurrentPro(imported: truccato, current: attuale);

      expect(r.isProUnlocked, isTrue);
      expect(r.proPlan, 'monthly');
      expect(r.proExpiryDateIso, DateTime(2026, 12, 20).toIso8601String());
    });

    test('un backup senza scadenza non rende il Pro eterno', () {
      final truccato = attuale.copyWith(clearProExpiryDateIso: true);

      final r = ProGuard.keepCurrentPro(imported: truccato, current: attuale);

      expect(r.proExpiryDateIso, DateTime(2026, 12, 20).toIso8601String());
    });

    test('un backup con Pro attivo non sblocca chi non ha il Pro', () {
      final senzaPro = const SettingsModel();

      final r = ProGuard.keepCurrentPro(imported: attuale, current: senzaPro);

      expect(r.isProUnlocked, isFalse);
      expect(r.proPlan, isNull);
      expect(r.proExpiryDateIso, isNull);
    });

    test('un backup con Pro disattivo non toglie il Pro a chi lo ha', () {
      final r = ProGuard.keepCurrentPro(
        imported: const SettingsModel(),
        current: attuale,
      );

      expect(r.isProUnlocked, isTrue);
      expect(r.proPlan, 'monthly');
    });

    test('le altre impostazioni arrivano dal backup', () {
      final dalBackup = const SettingsModel().copyWith(
        monthlySaving: 450,
        paydayDay: 10,
        isProUnlocked: true,
        proPlan: 'yearly',
      );

      final r = ProGuard.keepCurrentPro(imported: dalBackup, current: attuale);

      expect(r.monthlySaving, 450);
      expect(r.paydayDay, 10);
    });

    test('la prova gratuita gia usata resta usata', () {
      final conProva = const SettingsModel().copyWith(proTrialUsed: true);

      expect(
        ProGuard.keepCurrentPro(imported: const SettingsModel(), current: conProva)
            .proTrialUsed,
        isTrue,
      );
      expect(
        ProGuard.keepCurrentPro(imported: conProva, current: const SettingsModel())
            .proTrialUsed,
        isTrue,
      );
      expect(
        ProGuard.keepCurrentPro(
          imported: const SettingsModel(),
          current: const SettingsModel(),
        ).proTrialUsed,
        isFalse,
      );
    });
  });
}
