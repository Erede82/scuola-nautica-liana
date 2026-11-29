# Collaudo reale — QR universale idle (staging RC)

Live: `https://app-rc.autoscuolaliana.it` (Basic Auth)  
Build: `2026.11.27.7` / `LIANA-UNIVERSAL-QR-IDLE-STAGING-RC`  
Backend: staging Supabase (exchange v5, touch v4)

## PC

1. Accedi → Usa QR Code → inquadra dall’iPhone → Conferma → Home.
2. Verificare barra «Sessione computer» + «Esci».
3. Logout manuale → ritorno al login; iPhone resta autenticato.
4. Nuovo QR; lasciare inattivo: avviso ~8 min («Stai ancora studiando?»); logout ~10 min.
5. Login email/password: stesso avviso/logout locale (senza revoca JWT server).
6. Nessuna schermata «Computer della scuola» / pairing.

## iPhone

1. Scanner o codice manuale; conferma.
2. Durante timeout/logout PC la sessione telefono resta attiva.

## Note

- Polling rete non azzera il timer; solo interazione pointer / «Continua a studiare».
- Quiz: tap reali mantengono la sessione (chrome a livello app).
- Collaudo dispositivi reali: solo dopo verifica titolare.
