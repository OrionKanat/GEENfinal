# Integration contract

POST https://oqmdykrkbfdvvufgazsm.supabase.co/functions/v1/upload-catches
Headers: Content-Type: application/json; x-device-key: <private device key>.

Example body (fictional identifiers and coordinates):
```json
{"device_id":"00000000-0000-4000-8000-000000000001","catches":[{"fish_type_id":1,"caught_at":"2026-12-03T12:00:00Z","latitude":40.0,"longitude":-105.0,"device_record_id":"example-001"}]}
```

1–100 catches per batch. Stable device_record_id (1–200 characters) must survive retries. Database stores that value in observations.device_id (text), while registered_device_id is the actual device UUID. Device must be active, claimed and have an unrevoked credential matching its key. Success: {"ok":true,"inserted":1,"duplicates_skipped":0}. Retain offline queue until confirmed success; duplicate records count as accepted. Coordinates must be valid; timestamps parseable. Standard species IDs: 1 Brown, 2 Rainbow, 3 Brook, 4 Cutthroat Trout.

Website: sign in with Supabase Auth; handle_new_user creates profile. Call claim_device with p_code, then read own devices and mycopy_fish_observations under RLS. add_species(p_name), save_settings(p_device_id,p_settings), load_settings(p_device_id) require signed-in owner where applicable. get_settings(p_device_id) uses x-device-secret header and device secret, not x-device-key. pressure_cells(p_days) aggregates opt-in catches in 0.01 degree cells with at least three anglers. public_points is security-invoker and respects underlying RLS.

Admin: provision_device(p_name) returns device UUID, secret and claim code; distribute privately, never commit output. Firmware receives UUID and secret; user receives printed claim code. Legacy ingest_catch remains deployed but batch upload is preferred.

Deploy Edge Function with gateway JWT verification disabled only after reviewing device authentication. Service role key is read from server environment, not embedded in code. Firmware and website source are not part of Supabase and are not included here.
