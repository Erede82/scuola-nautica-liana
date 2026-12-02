# Percorso secondario revoca PC (proposta — non implementato)

La schermata allievo «Collega un computer» è ora minimale (scanner + idle 5m).
Gli endpoint Edge `device-login-revoke` (list/status/revoke) restano attivi.

## Opzioni da scegliere con il titolare

1. **Menu overflow discreto** sulla stessa pagina (icona «…» → «Computer collegati») con conferma revoca; iPhone indipendente.
2. **Schermata secondaria** raggiungibile solo da voce nascosta / long-press sul titolo.
3. **Solo staff/admin**: soft-revoke da pannello scuola, senza UI allievo.

## Vincoli

- Nessun logout iPhone come sostituto della revoca PC.
- Nessuna cancellazione storica.
- Timeout 10m / 12h, Hook, RLS invariati.
- Implementare solo dopo scelta esplicita del titolare.
