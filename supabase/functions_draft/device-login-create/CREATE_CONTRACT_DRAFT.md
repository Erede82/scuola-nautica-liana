# DRAFT — `device-login-create` (NON DEPLOYARE)

1. `sessionMode=school_kiosk` **senza** `workstationProof` valido → **403**.
2. Proof: hash pepperato confrontato con `school_workstation_sessions` attiva
   (non scaduta, non revocata, workstation active).
3. Salvare `workstation_session_id` sulla challenge.
4. `sessionMode=standard` invariato (nessuna postazione).
5. Il solo flag client `school_kiosk` **non** autorizza.
