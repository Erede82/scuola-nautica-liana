# QR staff / collegamento account — nota futura

Stato attuale (2026-11-28):

- Il **QR Login studente** (`CollegaComputerPage` / Edge approve studente) resta operativo.
- La voce **QR Code** nel drawer amministrativo è **nascosta**: mostrare un QR da inquadrare sullo stesso iPhone è incoerente, e l’approve backend autorizza solo account studente (nessuna elevazione privilegi staff).

Estensione futura (non implementata):

1. Flusso dedicato “collega sessione computer a account staff” con approve Edge distinto (ruolo staff, non studente).
2. UI: QR solo su **display fisso / PC della scuola**, mai come voce “scansiona da questo telefono”.
3. Nessuna modifica a JWT/Auth Hook/RLS senza piano di sicurezza dedicato.

Finché non esiste un utilizzo reale e sicuro, la voce resta nascosta.
