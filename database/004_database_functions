-- Catalog-derived definitions; whitespace normalized.
-- Auth trigger: derive a username from the email prefix and UUID suffix; insert the matching profile.
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
BEGIN
 -- Use NEW from the inserted Auth row; ignore conflicts.
 INSERT INTO public.users_data (user_id,username) VALUES (NEW.id,split_part(COALESCE(NEW.email,'user'),'@',1)||'_'||left(NEW.id::text,6)) ON CONFLICT DO NOTHING;
 RETURN NEW;
END; $$;
-- Location trigger: convert GPS longitude and latitude to a WGS84 geography point. Existing generated column overlap is noted in REVIEW.md.
CREATE OR REPLACE FUNCTION public.set_observation_location() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public','extensions' AS $$
BEGIN
 -- Only calculate a point when both coordinates are present.
 IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN NEW.location := ST_SetSRID(ST_MakePoint(NEW.longitude,NEW.latitude),4326)::geography; END IF;
 RETURN NEW;
END; $$;
-- Website RPC: p_code is the printed registration code. Returns JSON success or failure.
CREATE OR REPLACE FUNCTION public.claim_device(p_code text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
-- Read the authenticated user UUID; h is the normalized code hash, d is the device row, recent counts failures.
DECLARE uid uuid := auth.uid(); h text; d public.devices%ROWTYPE; recent int;
BEGIN
 -- Require a signed-in caller.
 IF uid IS NULL THEN RETURN jsonb_build_object('ok',false,'message','Please sign in first.'); END IF;
 -- Count failures during the previous hour.
 SELECT count(*) INTO recent FROM public.claim_attempts WHERE user_id=uid AND attempted_at > now()-interval '1 hour';
 -- Reject further attempts after ten failures.
 IF recent >= 10 THEN RETURN jsonb_build_object('ok',false,'message','Too many wrong codes. Try again in an hour.'); END IF;
 -- Remove punctuation, uppercase the code and hash it for lookup.
 h := encode(sha256(convert_to(upper(regexp_replace(p_code,'[^A-Za-z0-9]','','g')),'utf8')),'hex');
 -- Lock the matching unclaimed device to avoid simultaneous claims.
 SELECT * INTO d FROM public.devices WHERE claim_code_hash=h AND user_id IS NULL FOR UPDATE;
 -- Record unsuccessful claims without revealing whether the code was already used.
 IF NOT FOUND THEN INSERT INTO public.claim_attempts(user_id) VALUES(uid); RETURN jsonb_build_object('ok',false,'message','Code not found or already used.'); END IF;
 -- Assign the device to the authenticated user.
 UPDATE public.devices SET user_id=uid WHERE device_id=d.device_id;
 -- Associate any previously unowned catches for this device.
 UPDATE public.mycopy_fish_observations SET user_id=uid WHERE registered_device_id=d.device_id AND user_id IS NULL;
 RETURN jsonb_build_object('ok',true,'name',coalesce(d.device_name,'your device'));
END; $$;
-- Privileged RPC: p_name is a device label; returns hardware UUID, raw secret and printable claim code. Keep returned credentials out of GitHub.
CREATE OR REPLACE FUNCTION public.provision_device(p_name text DEFAULT NULL::text) RETURNS TABLE(device_id uuid,secret text,claim_code text) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
-- Initialize the code alphabet, random byte buffer, UUID and secret variables.
DECLARE alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; code text := ''; b bytea; i integer; sec text; id uuid := gen_random_uuid(); hashed_secret text;
BEGIN
 -- Generate ten random bytes for the claim code.
 b := gen_random_bytes(10);
 -- Convert each random byte into a character from the configured alphabet.
 FOR i IN 0..9 LOOP code := code || substr(alphabet,(get_byte(b,i)%32)+1,1); END LOOP;
 -- Combine two UUIDs into a secret without hyphens.
 sec := replace(gen_random_uuid()::text || gen_random_uuid()::text,'-','');
 -- Store a SHA-256 digest rather than the raw secret.
 hashed_secret := encode(sha256(convert_to(sec,'utf8')),'hex');
 -- Create an active, unclaimed device with hashed credentials.
 INSERT INTO public.devices(device_id,user_id,device_name,registered_at,is_active,secret_hash,claim_code_hash) VALUES(id,NULL,p_name,now(),true,hashed_secret,encode(sha256(convert_to(code,'utf8')),'hex'));
 -- Register the same secret hash for the newer batch-upload authentication path.
 INSERT INTO private.device_credentials(device_id,key_hash) VALUES(id,hashed_secret);
 -- Return raw credentials to the authorized provisioning caller.
 RETURN QUERY SELECT id,sec,code;
END; $$;
-- Batch RPC called by the Edge Function. Parameters: hardware UUID, private device key, JSON array of catches.
CREATE OR REPLACE FUNCTION public.ingest_device_catches(p_device_id uuid,p_device_key text,p_catches jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
-- Working variables hold owner, parsed catch fields, and inserted/duplicate counters.
DECLARE v_user_id uuid; v_catch jsonb; v_fish_type integer; v_caught_at timestamptz; v_lat double precision; v_lon double precision; v_record_id text; v_inserted integer:=0; v_duplicates integer:=0; v_rows integer;
BEGIN
 -- Validate required inputs, minimum key length and batch size of 1–100.
 IF p_device_id IS NULL OR p_device_key IS NULL OR length(p_device_key)<32 OR p_catches IS NULL OR jsonb_typeof(p_catches)<>'array' OR jsonb_array_length(p_catches) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid upload request'; END IF;
 -- Authenticate against the private hash, active device, claimed owner and non-revoked credential.
 SELECT d.user_id INTO v_user_id FROM public.devices d JOIN private.device_credentials c ON c.device_id=d.device_id WHERE d.device_id=p_device_id AND d.is_active=true AND d.user_id IS NOT NULL AND c.revoked_at IS NULL AND c.key_hash=encode(extensions.digest(p_device_key,'sha256'),'hex');
 -- Stop if authentication did not resolve a valid owner.
 IF v_user_id IS NULL THEN RAISE EXCEPTION 'Device authentication failed'; END IF;
 -- Process each JSON catch in the batch.
 FOR v_catch IN SELECT value FROM jsonb_array_elements(p_catches) LOOP
 -- Parse species ID, timestamp, coordinates and stable device record ID into database types.
 v_fish_type := (v_catch->>'fish_type_id')::integer; v_caught_at := (v_catch->>'caught_at')::timestamptz; v_lat := (v_catch->>'latitude')::double precision; v_lon := (v_catch->>'longitude')::double precision; v_record_id := v_catch->>'device_record_id';
 -- Reject missing fields, invalid coordinate bounds or record IDs outside 1–200 characters.
 IF v_fish_type IS NULL OR v_caught_at IS NULL OR v_lat IS NULL OR v_lon IS NULL OR v_lat NOT BETWEEN -90 AND 90 OR v_lon NOT BETWEEN -180 AND 180 OR v_record_id IS NULL OR length(v_record_id) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION 'Invalid catch data'; END IF;
 -- Store the authenticated owner, not a user ID supplied by the ESP32. The partial unique index skips repeated record IDs for the same hardware.
 INSERT INTO public.mycopy_fish_observations(fish_type_id,caught_at,latitude,longitude,device_id,user_id,registered_device_id) VALUES(v_fish_type,v_caught_at,v_lat,v_lon,v_record_id,v_user_id,p_device_id) ON CONFLICT(registered_device_id,device_id) WHERE registered_device_id IS NOT NULL AND device_id IS NOT NULL DO NOTHING;
 -- Read the number of rows actually inserted.
 GET DIAGNOSTICS v_rows=ROW_COUNT;
 -- Count new catches separately from duplicate retries.
 IF v_rows=1 THEN v_inserted:=v_inserted+1; ELSE v_duplicates:=v_duplicates+1; END IF;
 END LOOP;
 -- Record the latest successful upload time.
 UPDATE public.devices SET last_upload_at=now() WHERE device_id=p_device_id;
 -- Return upload counts so firmware can confirm the batch result.
 RETURN jsonb_build_object('ok',true,'inserted',v_inserted,'duplicates_skipped',v_duplicates);
END; $$;
-- Legacy single-catch RPC: authenticates with the devices.secret_hash field, not the private credential revocation check.
CREATE OR REPLACE FUNCTION public.ingest_catch(p_device_id uuid,p_secret text,p_fish_type integer,p_caught_at timestamptz,p_lat double precision,p_lng double precision) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE d public.devices%ROWTYPE;
BEGIN
 -- Find an active device whose stored hash matches the supplied secret.
 SELECT * INTO d FROM public.devices WHERE device_id=p_device_id AND is_active=true AND secret_hash=encode(sha256(convert_to(p_secret,'utf8')),'hex');
 -- Reject an unknown device or incorrect secret.
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown device' USING ERRCODE='28000'; END IF;
 -- Require the device to be claimed before uploading.
