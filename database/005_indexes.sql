-- Prevent reuse of non-null registration-code hashes.
CREATE UNIQUE INDEX devices_registration_code_hash_unique ON public.devices (registration_code_hash);
-- Prevent duplicate non-null claim-code hashes.
CREATE UNIQUE INDEX devices_claim_code_hash_key ON public.devices (claim_code_hash);
-- Speed up lookups of catches by owner.
CREATE INDEX fish_obs_user_idx ON public.mycopy_fish_observations (user_id);
-- Deduplicate retries using hardware UUID plus device-generated record ID; only non-null pairs are indexed.
CREATE UNIQUE INDEX unique_device_catch_record ON public.mycopy_fish_observations (registered_device_id, device_id) WHERE registered_device_id IS NOT NULL AND device_id IS NOT NULL;
