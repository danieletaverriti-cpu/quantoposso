import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quantoposso/app/state.dart';
import 'package:quantoposso/data/models.dart';
import 'home_shell.dart';
import 'package:quantoposso/services/app_lock_service.dart';
import 'package:quantoposso/ui/screens/security/app_pin_setup_screen.dart';

class OnboardingScreen extends StatefulWidget {
  final AppState state;
  const OnboardingScreen({super.key, required this.state});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();

  String _ageRange = '25-34';
  String _job = 'Operaio';
  String _reason = 'Risparmiare';
  String _goal = 'Auto';

  double _monthlySaving = 300;
  double _paydayDay = 28;
  bool _saving = false;

  bool _biometricAvailable = false;
bool _appLockEnabled = false;
String _appLockType = 'none'; // none | biometric | pin | biometric_pin
String? _appLockPin;

  @override
  void initState() {
    super.initState();

    final s = widget.state.settings;
    _monthlySaving = s.monthlySaving;
    _paydayDay = s.paydayDay.toDouble();

    if ((s.profileName ?? '').trim().isNotEmpty) {
      _nameCtrl.text = s.profileName!.trim();
    }

    _appLockEnabled = s.appLockEnabled;
    _appLockType = s.appLockType;
    _appLockPin = s.appLockPin;

    _loadBiometricAvailability();

  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBiometricAvailability() async {
    final available = await AppLockService.instance.isAvailable();
    if (!mounted) return;
    setState(() => _biometricAvailable = available);
  }

  String get _securitySubtitle {
    switch (_appLockType) {
      case 'biometric':
        return 'Face ID / impronta attivi';
      case 'pin':
        return 'PIN a 4 cifre attivo';
      case 'biometric_pin':
        return 'Biometria + PIN attivi';
      default:
        return 'Nessun blocco impostato';
    }
  }

  Future<void> _selectNoLock() async {
    setState(() {
      _appLockEnabled = false;
      _appLockType = 'none';
      _appLockPin = null;
    });
  }

  Future<void> _selectBiometric() async {
    setState(() {
      _appLockEnabled = true;
      _appLockType = 'biometric';
      _appLockPin = null;
    });
  }

  Future<void> _selectPinOnly() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AppPinSetupScreen(
          onCompleted: (pin) {
            _appLockEnabled = true;
            _appLockType = 'pin';
            _appLockPin = pin;
            Navigator.of(context).pop();
          },
        ),
      ),
    );

    if (!mounted) return;
    setState(() {});
  }

  Future<void> _selectBiometricPin() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AppPinSetupScreen(
          onCompleted: (pin) {
            _appLockEnabled = true;
            _appLockType = 'biometric_pin';
            _appLockPin = pin;
            Navigator.of(context).pop();
          },
        ),
      ),
    );

    if (!mounted) return;
    setState(() {});
  }

  Future<void> _finish() async {
    if (_saving) return;
    final ok = _formKey.currentState?.validate() ?? false;
    if (!ok) return;

    setState(() => _saving = true);

    final s = widget.state.settings;
    final name = _nameCtrl.text.trim();

    final profile = UserProfile(
      name: name,
      ageRange: _ageRange,
      job: _job,
      reason: _reason,
      goal: _goal,
    );

    await widget.state.saveSettings(
      s.copyWith(
        onboardingCompleted: true,
        monthlySaving: _monthlySaving,
        paydayDay: _paydayDay.round(),
        profileName: name,
        appLockEnabled: _appLockEnabled,
        appLockType: _appLockType,
        appLockPin: _appLockPin,
        clearAppLockPin: _appLockType == 'none',
        appLockSetupCompleted: true,
      ),
    );

    await widget.state.saveProfile(profile);

    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => HomeShell(state: widget.state)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final euro = _monthlySaving.toStringAsFixed(0);
    final topInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6FA),
        body: ListView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.zero,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            _OnboardingHeader(topInset: topInset),
            Transform.translate(
              offset: const Offset(0, -30),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      // ---------------- PROFILO ----------------
                      _OnbCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionTitle(
                              icon: Icons.person_outline_rounded,
                              title: 'Su di te',
                              subtitle:
                                  'Ci serve solo per parlarti meglio e personalizzare l’app.',
                            ),
                            const SizedBox(height: 18),
                            _FieldLabel('Come ti chiami?'),
                            TextFormField(
                              controller: _nameCtrl,
                              textInputAction: TextInputAction.next,
                              textCapitalization: TextCapitalization.words,
                              decoration: _fieldDeco(
                                prefixIcon: Icons.badge_outlined,
                                hint: 'Es. Daniele',
                              ),
                              validator: (v) {
                                final t = (v ?? '').trim();
                                if (t.isEmpty) return 'Inserisci il nome';
                                if (t.length < 2) return 'Nome troppo corto';
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            _DropRowPremium(
                              label: 'Fascia età',
                              icon: Icons.cake_outlined,
                              value: _ageRange,
                              items: const [
                                '18-24',
                                '25-34',
                                '35-44',
                                '45-54',
                                '55+',
                              ],
                              onChanged: (v) => setState(() => _ageRange = v),
                            ),
                            const SizedBox(height: 16),
                            _DropRowPremium(
                              label: 'Lavoro',
                              icon: Icons.work_outline_rounded,
                              value: _job,
                              items: const [
                                'Operaio',
                                'Impiegato',
                                'Autonomo',
                                'Studente',
                                'Altro',
                              ],
                              onChanged: (v) => setState(() => _job = v),
                            ),
                            const SizedBox(height: 16),
                            _DropRowPremium(
                              label: 'Perché usi Quanto Posso?',
                              icon: Icons.insights_outlined,
                              value: _reason,
                              items: const [
                                'Risparmiare',
                                'Controllare spese',
                                'Rientrare dai debiti',
                                'Altro',
                              ],
                              onChanged: (v) => setState(() => _reason = v),
                            ),
                            const SizedBox(height: 16),
                            _DropRowPremium(
                              label: 'Per cosa stai risparmiando?',
                              icon: Icons.emoji_events_outlined,
                              value: _goal,
                              items: const [
                                'Auto',
                                'Viaggio',
                                'Casa',
                                'Emergenze',
                                'Altro',
                              ],
                              onChanged: (v) => setState(() => _goal = v),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ---------------- BUDGET ----------------
                      _OnbCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionTitle(
                              icon: Icons.savings_outlined,
                              title: 'Il tuo budget',
                              subtitle:
                                  'Bastano due numeri: da qui calcoliamo la tua cifra di ogni giorno.',
                            ),
                            const SizedBox(height: 16),
                            _SavingCard(
                              euro: euro,
                              monthlySaving: _monthlySaving,
                              onMinus: () => setState(() {
                                _monthlySaving =
                                    (_monthlySaving - 10).clamp(0, 5000);
                              }),
                              onPlus: () => setState(() {
                                _monthlySaving =
                                    (_monthlySaving + 10).clamp(0, 5000);
                              }),
                              onSlider: (v) =>
                                  setState(() => _monthlySaving = v),
                            ),
                            const SizedBox(height: 14),
                            _PaydayCard(
                              day: _paydayDay,
                              onMinus: () => setState(() {
                                _paydayDay = (_paydayDay - 1).clamp(1, 31);
                              }),
                              onPlus: () => setState(() {
                                _paydayDay = (_paydayDay + 1).clamp(1, 31);
                              }),
                              onSlider: (v) => setState(() => _paydayDay = v),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ---------------- SICUREZZA ----------------
                      _OnbCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionTitle(
                              icon: Icons.lock_outline_rounded,
                              title: 'Sicurezza',
                              subtitle:
                                  'Proteggi l’app quando la apri. Puoi cambiare scelta quando vuoi.',
                            ),
                            const SizedBox(height: 16),
                            _SecurityCard(
                              biometricAvailable: _biometricAvailable,
                              currentType: _appLockType,
                              subtitle: _securitySubtitle,
                              onNoLock: _selectNoLock,
                              onBiometric: _selectBiometric,
                              onPin: _selectPinOnly,
                              onBiometricPin: _selectBiometricPin,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      SizedBox(
                        width: double.infinity,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                                color: const Color(0xFF2563EB)
                                    .withValues(alpha: 0.28),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: _saving ? null : _finish,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            icon: _saving
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.arrow_forward_rounded,
                                    color: Colors.white),
                            label: Text(
                              _saving ? 'Salvataggio...' : 'Iniziamo',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Potrai cambiare tutto dopo, dalle Impostazioni.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(
                        height: 12 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration _fieldDeco({IconData? prefixIcon, String? hint}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c, width: w),
      );

  return InputDecoration(
    hintText: hint,
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, color: const Color(0xFF64748B)),
    filled: true,
    fillColor: const Color(0xFFF6F8FC),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: b(const Color(0xFFE2E8F0)),
    enabledBorder: b(const Color(0xFFE2E8F0)),
    focusedBorder: b(const Color(0xFF2563EB), 1.6),
    errorBorder: b(const Color(0xFFDC2626)),
    focusedErrorBorder: b(const Color(0xFFDC2626), 1.6),
  );
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 7),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFF334155),
        ),
      ),
    );
  }
}

class _OnbCard extends StatelessWidget {
  final Widget child;
  const _OnbCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE8EDF6)),
        boxShadow: [
          BoxShadow(
            blurRadius: 24,
            offset: const Offset(0, 10),
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.07),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _OnboardingHeader extends StatelessWidget {
  final double topInset;
  const _OnboardingHeader({required this.topInset});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget bubble(double size, double alpha) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: alpha),
          ),
        );

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF6D4AE8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: Stack(
        children: [
          Positioned(right: -50, top: -40, child: bubble(190, 0.08)),
          Positioned(left: -60, bottom: -70, child: bubble(170, 0.06)),
          Padding(
            padding: EdgeInsets.fromLTRB(20, topInset + 18, 20, 58),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.20),
                        ),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Quanto Posso',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                Text(
                  'Benvenuto 👋',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ti servono due minuti. Poi ogni giorno vedrai una cifra sola: '
                  'quanto puoi spendere davvero.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: 0.92),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 18),
                const _StepPills(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaydayCard extends StatelessWidget {
  final double day;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final ValueChanged<double> onSlider;

  const _PaydayCard({
    required this.day,
    required this.onMinus,
    required this.onPlus,
    required this.onSlider,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFFF6F8FC),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quando ricevi di solito lo stipendio?',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Il tuo “mese” va da stipendio a stipendio: lo usiamo per sapere '
            'quanti giorni mancano al prossimo.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'Giorno ${day.round()}',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              _RoundIconButton(icon: Icons.remove_rounded, onTap: onMinus),
              const SizedBox(width: 8),
              _RoundIconButton(icon: Icons.add_rounded, onTap: onPlus),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            ),
            child: Slider(
              min: 1,
              max: 31,
              divisions: 30,
              value: day.clamp(1, 31),
              label: day.round().toString(),
              onChanged: onSlider,
            ),
          ),
          Row(
            children: [
              Text(
                '1',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                '31',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OnboardingBackground extends StatelessWidget {
  const _OnboardingBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF1D4ED8),
              Color(0xFF2563EB),
              Color(0xFFF4F6FA),
              Color(0xFFF4F6FA),
            ],
            stops: [0.0, 0.34, 0.34, 1.0],
          ),
        ),
        child: CustomPaint(painter: _OnboardingWavePainter()),
      ),
    );
  }
}

class _OnboardingWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.10);
    final path = Path()
      ..moveTo(0, size.height * 0.16)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.11,
        size.width * 0.56,
        size.height * 0.18,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.24,
        size.width,
        size.height * 0.19,
      )
      ..lineTo(size.width, 0)
      ..lineTo(0, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  final double radius;

  const _GlassCard({
    required this.child,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                blurRadius: 22,
                offset: const Offset(0, 14),
                color: Colors.black.withValues(alpha: 0.08),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _StepPills extends StatelessWidget {
  const _StepPills();

  @override
  Widget build(BuildContext context) {
    Widget pill(int n, String text) {
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$n',
                style: const TextStyle(
                  color: Color(0xFF1D4ED8),
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        pill(1, 'Profilo'),
        pill(2, 'Budget'),
        pill(3, 'Sicurezza'),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DropRowPremium extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const _DropRowPremium({
    required this.label,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        InputDecorator(
          decoration: _fieldDeco(prefixIcon: icon),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isDense: true,
              isExpanded: true,
              borderRadius: BorderRadius.circular(16),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Color(0xFF64748B),
              ),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
              items: items
                  .map(
                    (e) => DropdownMenuItem(
                      value: e,
                      child: Text(e),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _SavingCard extends StatelessWidget {
  final String euro;
  final double monthlySaving;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final ValueChanged<double> onSlider;

  const _SavingCard({
    required this.euro,
    required this.monthlySaving,
    required this.onMinus,
    required this.onPlus,
    required this.onSlider,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFFF6F8FC),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quanto vuoi risparmiare al mese?',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Lo mettiamo da parte prima di tutto: la cifra di ogni giorno è quello che resta. '
            'Meglio un importo che riesci davvero a mantenere: lo cambi quando vuoi.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                '$euro € / mese',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              _RoundIconButton(
                icon: Icons.remove_rounded,
                onTap: onMinus,
              ),
              const SizedBox(width: 8),
              _RoundIconButton(
                icon: Icons.add_rounded,
                onTap: onPlus,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            ),
            child: Slider(
              min: 0,
              max: 2000,
              divisions: 200,
              value: monthlySaving.clamp(0, 2000),
              onChanged: onSlider,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '0€',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                '2000€',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecurityCard extends StatelessWidget {
  final bool biometricAvailable;
  final String currentType;
  final String subtitle;
  final VoidCallback onNoLock;
  final VoidCallback onBiometric;
  final VoidCallback onPin;
  final VoidCallback onBiometricPin;

  const _SecurityCard({
    required this.biometricAvailable,
    required this.currentType,
    required this.subtitle,
    required this.onNoLock,
    required this.onBiometric,
    required this.onPin,
    required this.onBiometricPin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget option({
      required IconData icon,
      required String title,
      required String value,
      required VoidCallback onTap,
    }) {
      final selected = currentType == value;

      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFEEF2FF)
                : const Color(0xFFF6F8FC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? const Color(0xFF2563EB)
                  : const Color(0xFFE2E8F0),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF2563EB).withValues(alpha: 0.12)
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: selected
                      ? const Color(0xFF2563EB)
                      : const Color(0xFF6B7280),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? const Color(0xFF1D4ED8)
                        : null,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF2563EB),
                ),
            ],
          ),
        ),
      );
    }

    return Container(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF2563EB),
            ),
          ),
          const SizedBox(height: 12),
          option(
            icon: Icons.lock_open_rounded,
            title: 'Nessun blocco',
            value: 'none',
            onTap: onNoLock,
          ),
          const SizedBox(height: 10),
          if (biometricAvailable) ...[
            option(
              icon: Icons.face_rounded,
              title: 'Face ID / impronta',
              value: 'biometric',
              onTap: onBiometric,
            ),
            const SizedBox(height: 10),
          ],
          option(
            icon: Icons.pin_rounded,
            title: 'PIN a 4 cifre',
            value: 'pin',
            onTap: onPin,
          ),
          if (biometricAvailable) ...[
            const SizedBox(height: 10),
            option(
              icon: Icons.security_rounded,
              title: 'Biometria + PIN',
              value: 'biometric_pin',
              onTap: onBiometricPin,
            ),
          ],
        ],
      ),
    );
  }
}
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFEEF2FF),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: const Color(0xFF1D4ED8)),
        ),
      ),
    );
  }
}
class AppPinSetupScreen extends StatefulWidget {
  final void Function(String pin) onCompleted;

  const AppPinSetupScreen({
    super.key,
    required this.onCompleted,
  });

  @override
  State<AppPinSetupScreen> createState() => _AppPinSetupScreenState();
}

class _AppPinSetupScreenState extends State<AppPinSetupScreen> {
  String _firstPin = '';
  String _confirmPin = '';
  bool _confirmMode = false;
  String? _error;

  void _onDigit(String digit) {
    setState(() {
      if (!_confirmMode) {
        if (_firstPin.length < 4) _firstPin += digit;
        if (_firstPin.length == 4) {
          _confirmMode = true;
        }
      } else {
        if (_confirmPin.length < 4) _confirmPin += digit;
        if (_confirmPin.length == 4) {
          if (_confirmPin == _firstPin) {
            widget.onCompleted(_firstPin);
          } else {
            _error = 'I codici non coincidono';
            _firstPin = '';
            _confirmPin = '';
            _confirmMode = false;
          }
        }
      }
    });
  }

  void _backspace() {
    setState(() {
      if (!_confirmMode) {
        if (_firstPin.isNotEmpty) {
          _firstPin = _firstPin.substring(0, _firstPin.length - 1);
        }
      } else {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final value = _confirmMode ? _confirmPin : _firstPin;
    final theme = Theme.of(context);

    return Scaffold(
      body: Stack(
        children: [
          const _OnboardingBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: Center(
                      child: _GlassCard(
                        radius: 28,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Icon(
                                  Icons.lock_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                _confirmMode
                                    ? 'Conferma il PIN'
                                    : 'Scegli un PIN a 4 cifre',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _confirmMode
                                    ? 'Reinserisci il codice per confermare.'
                                    : 'Questo codice servirà per sbloccare Quanto Posso.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 22),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(4, (i) {
                                  final filled = i < value.length;
                                  return Container(
                                    width: 18,
                                    height: 18,
                                    margin: const EdgeInsets.symmetric(horizontal: 8),
                                    decoration: BoxDecoration(
                                      color: filled
                                          ? const Color(0xFF2563EB)
                                          : Colors.grey.shade300,
                                      shape: BoxShape.circle,
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 16),
                              if (_error != null)
                                Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              const Spacer(),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                                    _AppPinButton(
                                      label: digit,
                                      onTap: () => _onDigit(digit),
                                    ),
                                  const SizedBox(width: 84),
                                  _AppPinButton(
                                    label: '0',
                                    onTap: () => _onDigit('0'),
                                  ),
                                  _AppPinButton(
                                    icon: Icons.backspace_outlined,
                                    onTap: _backspace,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppPinButton extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  const _AppPinButton({
    this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          shape: const CircleBorder(),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1D4ED8),
          elevation: 0,
        ),
        child: icon != null
            ? Icon(icon)
            : Text(
                label!,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
      ),
    );
  }
}