import 'package:flutter/material.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('FAQ / Aiuto')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SectionTitle(title: 'Come funziona', theme: theme),

          const _FaqCard(
            title: 'A cosa serve l’app?',
            body: [
              'Quanto Posso ti dice ogni giorno quanto puoi spendere senza rovinare il tuo obiettivo di risparmio.',
              'Non guardi il saldo: guardi una cifra sola, quella di oggi.',
              'L’app tiene conto di:',
              '• entrate',
              '• spese fisse',
              '• spese già fatte',
              '• spese programmate',
              '• quanto vuoi mettere da parte ogni mese',
            ],
          ),

          const _FaqCard(
            title: 'Cosa significa “Oggi puoi spendere”?',
            body: [
              'È la quota che puoi spendere oggi restando nel budget.',
              'Si calcola dal budget che ti resta, diviso per i giorni che mancano alla fine del tuo mese (che va da stipendio a stipendio).',
              'Se superi la cifra, il giorno dopo l’app la ricalcola: la quota dei giorni successivi si abbassa un po’.',
              'Se diventa negativa significa che sei oltre il budget: l’app ti avvisa.',
            ],
          ),

          const _FaqCard(
            title: 'Cos’è il “mese” nell’app?',
            body: [
              'Il tuo mese non è quello del calendario: parte dal giorno in cui ricevi lo stipendio e finisce il giorno prima del successivo.',
              'Lo imposti in Impostazioni → Il tuo mese.',
              'Quando il ciclo finisce, ne parte uno nuovo in automatico.',
            ],
          ),

          const _FaqCard(
            title: 'Come viene calcolato il budget del mese?',
            body: [
              'Entrate del ciclo − spese fisse − risparmio che vuoi mettere da parte = budget disponibile.',
              'Da questo si tolgono le spese già fatte e quelle programmate.',
              'Quello che resta, diviso per i giorni rimasti, è la cifra di oggi.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Aggiungere movimenti', theme: theme),

          const _FaqCard(
            title: 'Come aggiungo una spesa o un’entrata?',
            body: [
              'Dalla Home usa i pulsanti Spesa o Entrata, oppure il tasto + al centro della barra in basso.',
              'Inserisci importo e nota: se la nota è riconoscibile (es. “caffè”, “benzina”) categoria e peso si compilano da soli. Puoi sempre cambiarli.',
            ],
          ),

          const _FaqCard(
            title: 'Cosa sono Giornaliera, Settimanale e Straordinaria?',
            body: [
              'Decidi quanto pesa una spesa sul budget:',
              '• Giornaliera → pesa sul budget di oggi (caffè, pranzo)',
              '• Settimanale → viene distribuita sui giorni della settimana (spesa al supermercato)',
              '• Straordinaria → viene distribuita su tutto il mese (un regalo, una riparazione)',
              'Così una spesa grossa non ti azzera la cifra di oggi.',
            ],
          ),

          const _FaqCard(
            title: 'Posso inserire una spesa a voce?',
            body: [
              'Sì, dalla Home puoi dettare la spesa (es. “12 euro pizza”) e l’app la compila per te.',
              'Hai 10 prove gratuite, poi serve PRO.',
              'Prima del salvataggio controlli sempre quello che ha capito.',
            ],
          ),

          const _FaqCard(
            title: 'Se sbaglio un importo o una categoria?',
            body: [
              'Apri il movimento dalla lista e modificalo o eliminalo.',
              'Il budget si aggiorna subito.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Spese programmate e fisse', theme: theme),

          const _FaqCard(
            title: 'Cosa sono le spese fisse?',
            body: [
              'Sono quelle che si ripetono ogni mese: affitto, abbonamenti, rate.',
              'Le trovi nella tab “Fisse”. Vengono tolte dal budget in automatico, così non devi inserirle ogni volta.',
            ],
          ),

          const _FaqCard(
            title: 'Cosa sono le spese programmate?',
            body: [
              'Sono spese future che sai già di dover pagare (una bolletta, una cena, un biglietto).',
              'Inserisci una spesa con una data futura e tocca “Programma spesa”: l’importo viene messo da parte subito, quindi la cifra di oggi è già più bassa e non ti sorprende dopo.',
              'Le vedi nella Home e nella tab “Fisse”, sotto “Programmate”.',
            ],
          ),

          const _FaqCard(
            title: 'Ho pagato una spesa programmata: cosa faccio?',
            body: [
              'Toccala e scegli “L’ho pagata”: diventa una spesa normale con la data di oggi.',
              'Se hai cambiato idea puoi modificarla o eliminarla.',
              'Il giorno prima (ore 18:00) e quello stesso (ore 9:00) ricevi un promemoria.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Obiettivi', theme: theme),

          const _FaqCard(
            title: 'A cosa servono gli obiettivi?',
            body: [
              'Sono i traguardi per cui stai mettendo da parte i soldi: un viaggio, un’auto, un fondo emergenze.',
              'Dai un nome, scegli una foto e segui i progressi.',
              'L’importo che vuoi risparmiare ogni mese lo imposti in Impostazioni → Risparmio.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Importare movimenti da Excel o CSV', theme: theme),

          const _FaqCard(
            title: 'Come importo gli estratti conto?',
            body: [
              'Vai in Menu → Importa movimenti (o Impostazioni → Strumenti).',
              '1. Scegli il file della banca (Excel .xlsx o CSV)',
              '2. Scegli il periodo da importare',
              '3. Controlli l’anteprima: puoi togliere righe e cambiare categorie',
              '4. Confermi e i movimenti entrano nell’app',
              'Vengono importati solo quelli del periodo scelto.',
            ],
          ),

          const _FaqCard(
            title: 'Quanti import posso fare?',
            body: [
              'Gratis: 2 import al mese.',
              'Con PRO: illimitati.',
            ],
          ),

          const _FaqCard(
            title: 'Cosa succede ai movimenti già presenti o ai giroconti?',
            body: [
              '• I movimenti con stessa data e importo già presenti sono segnalati “Già presente” e non selezionati.',
              '• I giroconti verso un conto risparmio sono segnalati come “Risparmio”: non vengono contati come spese, a meno che tu non scelga “Importa comunque come spesa”.',
              'Se importi spese e vedi i segni al contrario, usa l’interruttore “Gli importi positivi sono spese”.',
            ],
          ),

          const _FaqCard(
            title: 'Il mio file viene caricato da qualche parte?',
            body: [
              'No, il file viene letto sul telefono e non viene caricato.',
              'Solo se dai il consenso all’AI, per le righe che non riconosce, l’app invia una breve descrizione ripulita (senza IBAN, nomi, numeri di carta, telefoni, email e date) e l’importo, per proporre la categoria.',
              'Prima dell’invio vedi esattamente cosa verrà inviato e puoi annullare.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Intelligenza artificiale e privacy', theme: theme),

          const _FaqCard(
            title: 'I miei dati sono al sicuro?',
            body: [
              'Sì. Spese, entrate e obiettivi restano sul tuo telefono: non c’è un account e non li carichiamo da nessuna parte.',
              'L’unica eccezione è l’analisi AI, che parte solo se la attivi tu (vedi sotto).',
            ],
          ),

          const _FaqCard(
            title: 'Cosa fa l’analisi AI delle note?',
            body: [
              'Se la nota non è riconoscibile, l’AI propone categoria e peso della spesa.',
              'È una funzione PRO e funziona solo con il tuo consenso.',
              'Vengono inviati solo il testo della nota e l’importo, senza nome né altri dati personali, al nostro server e ad Anthropic (Claude) per elaborare la risposta.',
              'Per questo non scrivere nelle note informazioni che non vuoi condividere, ad esempio dati sulla salute.',
            ],
          ),

          const _FaqCard(
            title: 'Come disattivo l’AI?',
            body: [
              'In Impostazioni → Privacy spegni “Analisi AI delle note”.',
              'Da quel momento non viene inviato più nulla e l’app usa solo il riconoscimento sul telefono.',
            ],
          ),

          const _FaqCard(
            title: 'Come proteggo l’app con Face ID o PIN?',
            body: [
              'Vai in Impostazioni → Blocca app e scegli Face ID / impronta, PIN a 4 cifre oppure entrambi.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'Notifiche', theme: theme),

          const _FaqCard(
            title: 'A cosa servono le notifiche?',
            body: [
              'Puoi attivarle in Impostazioni → Notifiche:',
              '• Budget al mattino → quanto puoi spendere oggi',
              '• Esito giornata → com’è andata oggi',
              '• Promemoria spese → se dimentichi di inserirle',
              '• Fine ciclo → incoraggiamento o avviso negli ultimi giorni',
              'Ricevi anche i promemoria delle spese programmate.',
            ],
          ),

          const _FaqCard(
            title: 'Le notifiche non arrivano: cosa controllo?',
            body: [
              'Sul tuo iPhone:',
              '• Impostazioni → Notifiche → Quanto Posso: tutto attivo',
              '• Controlla che non sia attiva una Modalità Focus che le silenzia',
              '• Se usi “Riepilogo notifiche”, togli Quanto Posso dal riepilogo per riceverle subito',
              'Poi controlla in Impostazioni → Notifiche dell’app che gli orari siano quelli giusti.',
            ],
          ),

          const SizedBox(height: 10),
          _SectionTitle(title: 'PRO e backup', theme: theme),

          const _FaqCard(
            title: 'Cosa include PRO?',
            body: [
              '• Statistiche avanzate e grafici completi',
              '• Previsione spese',
              '• Backup automatico e ripristino rapido',
              '• Export PDF e CSV',
              '• Import Excel/CSV illimitato',
              '• Analisi AI delle note e nota vocale illimitata',
              'C’è una prova gratuita di 7 giorni, poi abbonamento mensile o annuale.',
            ],
          ),

          const _FaqCard(
            title: 'Come annullo o ripristino l’abbonamento?',
            body: [
              'L’abbonamento si gestisce dalle impostazioni del tuo Apple ID (App Store → il tuo profilo → Abbonamenti).',
              'Se hai cambiato telefono, in schermata PRO tocca “Ripristina acquisti”.',
            ],
          ),

          const _FaqCard(
            title: 'Come faccio il backup dei dati?',
            body: [
              'Con PRO il backup è automatico. Puoi anche crearne e ripristinarne uno a mano da Impostazioni → Esporta e backup.',
              'Se cambi telefono o reinstalli l’app, ripristina il backup per ritrovare tutto.',
            ],
          ),

          const SizedBox(height: 20),
          Center(
            child: Text(
              'Non trovi la risposta? Scrivici a quantoposso.app@gmail.com',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Consiglio: inserisci le spese ogni giorno per avere un budget più preciso.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final ThemeData theme;

  const _SectionTitle({required this.title, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 10),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w900,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _FaqCard extends StatelessWidget {
  final String title;
  final List<String> body;

  const _FaqCard({
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          children: [
            for (final line in body) ...[
              Text(line, style: const TextStyle(height: 1.35)),
              const SizedBox(height: 5),
            ],
          ],
        ),
      ),
    );
  }
}
