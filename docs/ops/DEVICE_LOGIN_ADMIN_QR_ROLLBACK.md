# Rollback — QR login gestionale admin

## Principio

Il flusso allievo resta operativo se le Edge student e il ramo Hook `liana_pc` restano intatti. Rollback admin = spegnere feature + rimuovere Edge admin + ripristinare Hook/SQL se necessario.

## Passi (staging)

1. **FE:** `DeviceLoginAdminQrConfig.enabled = false` (o build senza flag).
2. **Edge:** undeploy / non invocare `device-login-admin-*`.
3. **Auth Hook:** ripristinare versione solo-studente da backup pre-deploy (rimuove emissione `liana_admin_pc`).
4. **Sessioni:** soft-revoke `device_login_pc_sessions` dove `audience='admin'`.
5. **SQL (solo se necessario):** non droppare colonne audience in emergenza; lasciare default `student`. Eventuale drop constraint/colonne solo con backup e finestra dedicata.
6. **Verifica:** smoke QR allievo PASS; nessun claim `liana_admin_pc` su JWT nuovi.

## Non fare

- Non force-push.
- Non cancellare `device_login_challenges` studente.
- Non disabilitare Auth Hook intero (rompe QR allievo).
