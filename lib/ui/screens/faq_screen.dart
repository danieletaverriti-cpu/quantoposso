import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const String _supportEmail = 'quantoposso.app@gmail.com';

class FaqScreen extends StatefulWidget {
  /// Se presente, mostra la scheda "Rivedi il giro".
  final VoidCallback? onReplayTour;

  const FaqScreen({super.key, this.onReplayTour});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(_FaqItem it) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return it.title.toLowerCase().contains(q) ||
        it.body.any((l) => l.toLowerCase().contains(q));
  }

  Future<void> _writeUs() async {
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query: 'subject=${Uri.encodeComponent('Aiuto con Quanto Posso')}',
    );
    try {
      await launchUrl(uri);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scrivici a $_supportEmail')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;

    final visible = <_FaqSection>[];
    for (final s in _faqSections) {
      final items = s.items.where(_matches).toList();
      if (items.isNotEmpty) {
        visible.add(_FaqSection(
          title: s.title,
          icon: s.icon,
          color: s.color,
          items: items,
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aiuto'),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _Hero(
            controller: _search,
            onChanged: (v) => setState(() => _query = v.trim()),
            onClear: () {
              _search.clear();
              setState(() => _query = '');
            },
          ),
          if (!searching) ...[
            const SizedBox(height: 16),
            const _ThreeSteps(),
            if (widget.onReplayTour != null) ...[
              const SizedBox(height: 12),
              _ReplayTourCard(onTap: widget.onReplayTour!),
            ],
          ],
          const SizedBox(height: 6),
          for (final s in visible) ...[
            _SectionHeader(section: s),
            for (final it in s.items)
              _FaqCard(
                key: ValueKey('${s.title}|${it.title}|$searching'),
                item: it,
                color: s.color,
                startOpen: searching,
              ),
          ],
          if (visible.isEmpty) const _NoResults(),
          const SizedBox(height: 18),
          _ContactCard(onTap: _writeUs),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- data

class _FaqItem {
  final String title;
  final List<String> body;
  const _FaqItem(this.title, this.body);
}

class _FaqSection {
  final String title;
  final IconData icon;
  final Color color;
  final List<_FaqItem> items;
  const _FaqSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });
}

const List<_FaqSection> _faqSections = [
  _FaqSection(
    title: 'Come funziona',
    icon: Icons.lightbulb_rounded,
    color: Color(0xFF2563EB),
    items: [
      _FaqItem(
        'A cosa serve l’app?',
        [
          'Quanto Posso risponde a una domanda sola: “oggi quanto posso spendere?”.',
          'Non devi più guardare il saldo e fare i conti a mente: l’app li fa per te e ti dà una cifra per oggi, senza rovinare il tuo obiettivo di risparmio.',
          'Per farlo tiene conto di:',
          '• le tue entrate',
          '• le spese fisse',
          '• quanto vuoi mettere da parte',
          '• le spese che hai già fatto e quelle che hai programmato',
        ],
      ),
      _FaqItem(
        'Cosa significa “Oggi puoi spendere”?',
        [
          'È la quota che puoi spendere oggi restando nel budget.',
          'Si calcola dividendo quello che ti resta per i giorni che mancano al prossimo stipendio.',
          'Se un giorno spendi di più, nessun dramma: i giorni dopo la cifra si abbassa un po’ e il conto torna.',
          'Se diventa negativa, vuol dire che sei oltre il budget del ciclo e l’app te lo dice.',
        ],
      ),
      _FaqItem(
        'Cos’è il “mese” nell’app?',
        [
          'Il tuo mese non è quello del calendario: parte dal giorno in cui ricevi lo stipendio e finisce il giorno prima del successivo.',
          'Lo imposti in Impostazioni → Il tuo mese. Quando il ciclo finisce, ne parte uno nuovo da solo.',
        ],
      ),
      _FaqItem(
        'Come viene calcolato il budget?',
        [
          'Entrate del ciclo − spese fisse − risparmio = budget disponibile.',
          'Da questo si tolgono le spese che fai e quelle programmate. Quello che resta, diviso per i giorni rimasti, è la cifra di oggi.',
        ],
      ),
      _FaqItem(
        'Un esempio con i numeri',
        [
          'Entrate 1.800 €, fisse 700 €, risparmio 300 €: il budget del ciclo è 800 €.',
          'Hai già speso 200 €, quindi ti restano 600 €.',
          'Mancano 15 giorni: 600 € ÷ 15 = 40 € al giorno.',
          'Oggi spendi 25 €? Ti restano 15 € per oggi.',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'Aggiungere movimenti',
    icon: Icons.add_circle_rounded,
    color: Color(0xFF0EA5E9),
    items: [
      _FaqItem(
        'Come aggiungo una spesa o un’entrata?',
        [
          'Dalla Home tocca Spesa o Entrata, oppure usa il + al centro della barra in basso.',
          'Scrivi importo e nota. Se la nota è riconoscibile (es. “caffè”, “benzina”), categoria e peso si compilano da soli. Puoi sempre cambiarli.',
        ],
      ),
      _FaqItem(
        'Giornaliera, Settimanale, Straordinaria?',
        [
          'Decidi quanto pesa una spesa sulla cifra di oggi:',
          '• Giornaliera → pesa tutta oggi (un caffè, il pranzo)',
          '• Settimanale → si distribuisce sui giorni della settimana (la spesa grossa)',
          '• Straordinaria → si distribuisce su tutto il mese (un regalo, una visita, una riparazione)',
          'Così una spesa grande non ti azzera la giornata. Il totale del ciclo però resta lo stesso.',
        ],
      ),
      _FaqItem(
        'Posso inserire una spesa a voce?',
        [
          'Sì! Tocca il microfono nella Home e di’, per esempio, “12 euro pizza”: l’app compila tutto per te.',
          'Hai 10 prove gratuite, poi serve PRO. Prima di salvare controlli sempre quello che ha capito.',
        ],
      ),
      _FaqItem(
        'Ho sbagliato un importo o una categoria',
        [
          'Nessun problema: apri il movimento dalla lista e modificalo o eliminalo. Il budget si aggiorna subito.',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'Spese programmate e fisse',
    icon: Icons.event_repeat_rounded,
    color: Color(0xFF7C3AED),
    items: [
      _FaqItem(
        'Cosa sono le spese fisse?',
        [
          'Sono quelle che tornano ogni mese: affitto, abbonamenti, rate.',
          'Le trovi nella tab “Fisse” e vengono tolte dal budget in automatico, così non le devi inserire ogni volta.',
        ],
      ),
      _FaqItem(
        'Cosa sono le spese programmate?',
        [
          'Sono spese future che sai già di dover fare: una bolletta, una cena, un biglietto.',
          'Inserisci la spesa con una data futura e tocca “Programma spesa”: l’importo viene messo da parte subito, quindi la cifra di oggi lo considera già e dopo non hai sorprese.',
          'Le trovi nella Home e nella tab “Fisse”, sotto “Programmate”.',
        ],
      ),
      _FaqItem(
        'L’ho pagata: cosa faccio?',
        [
          'Toccala e scegli “L’ho pagata”: diventa una spesa normale con la data di oggi.',
          'Se hai cambiato idea puoi modificarla o eliminarla.',
          'Ti ricordiamo noi: una notifica la sera prima (18:00) e una il giorno stesso (9:00).',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'Obiettivi',
    icon: Icons.emoji_events_rounded,
    color: Color(0xFFF59E0B),
    items: [
      _FaqItem(
        'A cosa servono gli obiettivi?',
        [
          'Sono i traguardi per cui metti da parte i soldi: un viaggio, un’auto, un fondo emergenze.',
          'Dai un nome, scegli una foto e guarda i progressi crescere.',
          'Quanto vuoi risparmiare ogni mese lo imposti in Impostazioni → Risparmio.',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'Importare da Excel o CSV',
    icon: Icons.table_view_rounded,
    color: Color(0xFF14B8A6),
    items: [
      _FaqItem(
        'Come importo l’estratto conto?',
        [
          'Vai in Menu → Importa movimenti.',
          '1. Scegli il file della banca (Excel .xlsx o CSV)',
          '2. Scegli il periodo da importare',
          '3. Controlla l’anteprima: puoi togliere righe e cambiare categorie',
          '4. Conferma e i movimenti entrano nell’app',
          'Vengono importati solo quelli del periodo che hai scelto.',
        ],
      ),
      _FaqItem(
        'Quanti import posso fare?',
        [
          'Gratis: 2 import al mese.',
          'Con PRO: illimitati.',
        ],
      ),
      _FaqItem(
        'E i duplicati o i giroconti?',
        [
          '• I movimenti già presenti (stessa data e importo) sono segnati “Già presente” e non vengono selezionati.',
          '• I giroconti verso un conto risparmio sono segnati “Risparmio” e non contano come spese, a meno che tu non scelga “Importa comunque come spesa”.',
          'Se vedi i segni al contrario, usa l’interruttore “Gli importi positivi sono spese”.',
        ],
      ),
      _FaqItem(
        'Il mio file viene caricato da qualche parte?',
        [
          'No: il file viene letto sul tuo telefono.',
          'Solo se dai il consenso all’AI, per le righe che non riconosce l’app invia una breve descrizione ripulita (senza IBAN, nomi, carte, telefoni, email e date) e l’importo, per proporre la categoria.',
          'Prima di inviare vedi esattamente cosa parte, e puoi annullare.',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'AI, privacy e sicurezza',
    icon: Icons.shield_rounded,
    color: Color(0xFF6366F1),
    items: [
      _FaqItem(
        'I miei dati sono al sicuro?',
        [
          'Sì. Spese, entrate e obiettivi restano sul tuo telefono: non c’è nessun account e non li carichiamo da nessuna parte.',
          'L’unica eccezione è l’analisi AI, e parte solo se la attivi tu.',
        ],
      ),
      _FaqItem(
        'Cosa fa l’analisi AI delle note?',
        [
          'Se la nota non è riconoscibile, l’AI propone categoria e peso della spesa. È una funzione PRO e funziona solo con il tuo consenso.',
          'Vengono inviati solo il testo della nota e l’importo, senza il tuo nome né altri dati, al nostro server e ad Anthropic (Claude) per elaborare la risposta.',
          'Per questo non scrivere nelle note cose che non vuoi condividere, ad esempio dati sulla salute.',
        ],
      ),
      _FaqItem(
        'Come disattivo l’AI?',
        [
          'In Impostazioni → Privacy spegni “Analisi AI delle note”. Da quel momento non viene inviato più nulla.',
        ],
      ),
      _FaqItem(
        'Come blocco l’app con Face ID o PIN?',
        [
          'Vai in Impostazioni → Blocca app e scegli Face ID / impronta, PIN a 4 cifre oppure entrambi.',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'Notifiche',
    icon: Icons.notifications_rounded,
    color: Color(0xFFF97316),
    items: [
      _FaqItem(
        'Quali notifiche posso avere?',
        [
          'In Impostazioni → Notifiche scegli tu:',
          '• Budget al mattino → quanto puoi spendere oggi',
          '• Esito giornata → com’è andata oggi',
          '• Promemoria spese → se dimentichi di inserirle',
          '• Fine ciclo → incoraggiamento o avviso negli ultimi giorni',
          'Più i promemoria delle spese programmate.',
        ],
      ),
      _FaqItem(
        'Non mi arrivano: cosa controllo?',
        [
          'Sul tuo iPhone:',
          '• Impostazioni → Notifiche → Quanto Posso: tutto attivo',
          '• Controlla che una Modalità Focus non le stia silenziando',
          '• Se usi “Riepilogo notifiche”, togli Quanto Posso dal riepilogo per riceverle subito',
        ],
      ),
    ],
  ),
  _FaqSection(
    title: 'PRO e backup',
    icon: Icons.workspace_premium_rounded,
    color: Color(0xFFFFB300),
    items: [
      _FaqItem(
        'Cosa include PRO?',
        [
          '• Statistiche avanzate e grafici completi',
          '• Previsione spese',
          '• Backup automatico e ripristino rapido',
          '• Export PDF e CSV',
          '• Import Excel/CSV illimitato',
          '• Analisi AI delle note e nota vocale illimitata',
          'Puoi provarlo gratis per 7 giorni, poi scegli mensile o annuale.',
        ],
      ),
      _FaqItem(
        'Come annullo o ripristino l’abbonamento?',
        [
          'L’abbonamento si gestisce dal tuo Apple ID (App Store → il tuo profilo → Abbonamenti).',
          'Se hai cambiato telefono, nella schermata PRO tocca “Ripristina acquisti”.',
        ],
      ),
      _FaqItem(
        'Come faccio il backup?',
        [
          'Con PRO il backup è automatico. Puoi anche crearne o ripristinarne uno a mano da Impostazioni → Esporta e backup.',
          'Se cambi telefono o reinstalli l’app, ripristina il backup e ritrovi tutto.',
        ],
      ),
    ],
  ),
];

// ---------------------------------------------------------------- widgets

class _Hero extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _Hero({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.favorite_rounded,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Ciao! Come possiamo\naiutarti?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Qui trovi le risposte alle domande più comuni. '
            'Se manca qualcosa, scrivici: leggiamo tutto noi.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'Cerca (es. voce, import, notifiche)',
              hintStyle: const TextStyle(
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w600,
              ),
              filled: true,
              fillColor: Colors.white,
              prefixIcon:
                  const Icon(Icons.search_rounded, color: Color(0xFF64748B)),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: Color(0xFF64748B)),
                      onPressed: onClear,
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThreeSteps extends StatelessWidget {
  const _ThreeSteps();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget step(int n, String title, String sub, Color c) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Text(
                '$n',
                style: TextStyle(
                  color: c,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: dark ? cs.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'In 20 secondi',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 6),
          step(1, 'Imposti le basi',
              'Stipendio, spese fisse e quanto vuoi risparmiare.',
              const Color(0xFF2563EB)),
          step(2, 'Ricevi una cifra al giorno',
              'È quanto puoi spendere oggi senza rovinare il tuo obiettivo.',
              const Color(0xFF7C3AED)),
          step(3, 'Segni le spese e si aggiorna',
              'Anche a voce. Il budget si ricalcola da solo.',
              const Color(0xFF10B981)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final _FaqSection section;
  const _SectionHeader({required this.section});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: section.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(section.icon, size: 19, color: section.color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              section.title,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqCard extends StatelessWidget {
  final _FaqItem item;
  final Color color;
  final bool startOpen;

  const _FaqCard({
    super.key,
    required this.item,
    required this.color,
    required this.startOpen,
  });

  static final RegExp _numbered = RegExp(r'^(\d)\.\s+(.*)$');

  Widget _line(BuildContext context, String line) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 14.5,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: cs.onSurface.withValues(alpha: 0.88),
    );

    if (line.startsWith('• ')) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 7, right: 10, left: 2),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            Expanded(child: Text(line.substring(2), style: style)),
          ],
        ),
      );
    }

    final m = _numbered.firstMatch(line);
    if (m != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(right: 10, top: 1),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Text(
                m.group(1)!,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            Expanded(child: Text(m.group(2)!, style: style)),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(line, style: style),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: dark ? cs.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: startOpen,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: color,
          collapsedIconColor: color,
          title: Text(
            item.title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15.5,
              height: 1.25,
            ),
          ),
          children: [
            Container(
              height: 3,
              width: 34,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            for (final l in item.body) _line(context, l),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 44, color: cs.onSurfaceVariant),
          const SizedBox(height: 10),
          const Text(
            'Nessun risultato',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 4),
          Text(
            'Prova con un’altra parola, oppure scrivici qui sotto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ContactCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(Icons.mail_rounded, color: Colors.white),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Non hai trovato la risposta?',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Scrivici, ti rispondiamo noi.',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReplayTourCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ReplayTourCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: dark ? cs.surfaceContainerHigh : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.35)),
          ),
          child: Row(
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
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rivedi il giro',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Ti mostro di nuovo dove toccare, in 30 secondi.',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
