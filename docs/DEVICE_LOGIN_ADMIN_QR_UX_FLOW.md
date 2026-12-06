# QR gestionale — flusso UX e collaudo

## Modello definitivo

1. **Computer** → mostra QR gestionale (login: «Mostra QR gestionale sul PC»).
2. **Cellulare** → Account → verifica di sicurezza (app autenticatore) se richiesta.
3. **Cellulare** → «Collega un computer» → scansione QR.
4. **Backend** → inspect / MFA / approve / exchange / claim `liana_admin_pc`.
5. **Computer** → apre il gestionale.

QR allievi: percorso separato (audience student). Sicurezza invariata.

## Evoluzione futura (non implementata)

Conferma in-app «Autorizza accesso» / «Rifiuta accesso» con verifica forte
dimostrabile lato server e vincolo alla challenge del computer.
TOTP resta alternativa sicura. Nessun approve senza MFA verificabile.
Nessuna modifica Edge/Hook in questo documento.

## Piano collaudo

1. Completare e **confermare** l’app autenticatore (stato Auth: verified).
2. Computer: generare QR gestionale dalla login.
3. Cellulare: scanner → codice autenticatore → conferma.
4. Computer: ingresso gestionale; cellulare stabile.
