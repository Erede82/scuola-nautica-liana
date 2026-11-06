# Contesto app Scuola Nautica Liana

Documento di continuità per una nuova conversazione del coordinatore. Aggiornato il 6 novembre 2026, al momento della configurazione degli agenti. Non contiene dati personali.

## Architettura

L’app degli allievi e dello staff è Flutter e usa Supabase (PostgreSQL, Auth, RLS). Il sito marketing è un progetto separato sotto `marketing/` e non va modificato insieme all’app.

I domini di pubblicazione, quando un deploy sarà autorizzato, sono fissati in `.cursor/rules/hostinger-deploy-domains.mdc`: l’app su `app.autoscuolaliana.it`, il marketing su `autoscuolaliana.it`.

## Moduli

- Quiz per schede lezione, multischede e simulazioni d’esame.
- Patenti di studio disponibili: «Entro le 12 miglia motore» (`A12`) e «Patente D1» (`D1`). «Patente a vela» è presente e non disponibile.
- Accessi studio per lo staff, con richieste di un nuovo ciclo di allenamento.
- Tutor di generazione testi, fuori dal runtime dell’allievo. La generazione massiva resta un’operazione non autorizzata.
- Registro pratiche e backoffice, distinti dai cicli di allenamento dell’app.

## A12 e D1

Nel database `questions.license_category` e le multischede usano i codici `A12` e `D1`. Il catalogo Flutter di «Entro le 12 miglia motore» ha 14 argomenti e 328 schede (`quizSheets`). D1 riusa lo stesso elenco di lezioni. I conteggi del catalogo sono quattro volte la dimensione SIDA per argomento (82 schede di riferimento). La ricostruzione dell’appartenenza ufficiale delle domande alle schede SIDA è ancora aperta: non ridurre `quizSheets` a 82 e non inventare o cancellare domande per chiudere quel lavoro.

## Allenamento e ripasso

I cicli progressivi e il ripasso errori sono nel codice locale. Una risposta sbagliata entra nel ripasso. Una risposta corretta data nel ripasso la segna come recuperata. Un errore successivo, anche in una scheda lezione, la riporta tra gli attivi e aumenta il conteggio, senza cancellare lo storico. Lo stesso evento non va contato due volte. Le simulazioni d’esame non alimentano questo ripasso.

## Stato verificato

- HEAD del 6 novembre 2026: `af6ca57affc20b6996c5c29d21693c417a563bc5`.
- Ultima suite Flutter eseguita in quella sessione: 175 test passati. Questa configurazione non li ha rieseguiti.
- PostgreSQL di produzione letto in sola lettura: versione 17.6. La migrazione `20261105160000_practice_cycles.sql` non risultava applicata. Lo schema necessario è risultato compatibile e non è stata richiesta una correzione SQL.
- La stessa migrazione è stata applicata solo su PostgreSQL 17 isolato, poi rimosso.
- L’elenco backup della CLI non ha restituito un backup scaricabile. Il point-in-time recovery risultava disattivato. Un backup logico completo e una prova di ripristino non sono stati eseguiti.
- Il rilascio non è autorizzato.

## Working tree da non confondere con HEAD

Al momento di questa configurazione risultavano già modificati, e vanno lasciati intatti salvo una richiesta successiva:

- `lib/pages/practice_review_player_page.dart`
- `test/multi_topic_quiz_setup_ux_test.dart`
- i file HTML in `marketing/sito-liana/`
- il lavoro non correlato in `marketing/sito-liana-v2/`, `marketing/sito-liana/_qa/` e `.tmp_marketing_deploy/`

## Rischi aperti

Pubblicare l’app prima della migrazione chiamerebbe RPC assenti. Applicare la migrazione senza un backup verificato non ha un ripristino dimostrato. Se dopo la migrazione gli allievi hanno già scritto nelle nuove tabelle, il recupero non è un ripristino completo del dump precedente: si corregge in avanti, per non perdere i quiz registrati dopo il backup.

## Coordinamento

Conversazione principale: **LIANA — Coordinatore App**.

Specialisti, da chiamare solo quando servono:

- `liana-db-guard` per Supabase e PostgreSQL
- `liana-flutter-reviewer` per l’interfaccia
- `liana-qa-reviewer` prima di chiudere una modifica
