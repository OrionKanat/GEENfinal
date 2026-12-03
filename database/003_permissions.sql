-- Catalog-derived definitions; whitespace normalized.
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
BEGIN
 INSERT INTO public.users_data (user_id,username) VALUES (NEW.id,split_part(COALESCE(NEW.email,'user'),'@',1)||'_'||left(NEW.id::text,6)) ON CONFLICT DO NOTHING;
 RETURN NEW;
END; $$;
CREATE OR REPLACE FUNCTION public.set_observation_location() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public','extensions' AS $$
BEGIN
 IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN NEW.location := ST_SetSRID(ST_MakePoint(NEW.longitude,NEW.latitude),4326)::geography; END IF;
 RETURN NEW;
END; $$;
CREATE OR REPLACE FUNCTION public.claim_device(p_code text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE uid uuid := auth.uid(); h text; d public.devices%ROWTYPE; recent int;
BEGIN
 IF uid IS NULL THEN RETURN jsonb_build_object('ok',false,'message','Please sign in first.'); END IF;
 SELECT count(*) INTO recent FROM public.claim_attempts WHERE user_id=uid AND attempted_at > now()-interval '1 hour';
 IF recent >= 10 THEN RETURN jsonb_build_object('ok',false,'message','Too many wrong codes. Try again in an hour.'); END IF;
 h := encode(sha256(convert_to(upper(regexp_replace(p_code,'[^A-Za-z0-9]','','g')),'utf8')),'hex');
 SELECT * INTO d FROM public.devices WHERE claim_code_hash=h AND user_id IS NULL FOR UPDATE;
 IF NOT FOUND THEN INSERT INTO public.claim_attempts(user_id) VALUES(uid); RETURN jsonb_build_object('ok',false,'message','Code not found or already used.'); END IF;
 UPDATE public.devices SET user_id=uid WHERE device_id=d.device_id;
 UPDATE public.mycopy_fish_observations SET user_id=uid WHERE registered_device_id=d.device_id AND user_id IS NULL;
 RETURN jsonb_build_object('ok',true,'name',coalesce(d.device_name,'your device'));
END; $$;
CREATE OR REPLACE FUNCTION public.provision_device(p_name text DEFAULT NULL::text) RETURNS TABLE(device_id uuid,secret text,claim_code text) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; code text := ''; b bytea; i integer; sec text; id uuid := gen_random_uuid(); hashed_secret text;
BEGIN
 b := gen_random_bytes(10);
 FOR i IN 0..9 LOOP code := code || substr(alphabet,(get_byte(b,i)%32)+1,1); END LOOP;
 sec := replace(gen_random_uuid()::text || gen_random_uuid()::text,'-','');
 hashed_secret := encode(sha256(convert_to(sec,'utf8')),'hex');
 INSERT INTO public.devices(device_id,user_id,device_name,registered_at,is_active,secret_hash,claim_code_hash) VALUES(id,NULL,p_name,now(),true,hashed_secret,encode(sha256(convert_to(code,'utf8')),'hex'));
 INSERT INTO private.device_credentials(device_id,key_hash) VALUES(id,hashed_secret);
 RETURN QUERY SELECT id,sec,code;
END; $$;
CREATE OR REPLACE FUNCTION public.ingest_device_catches(p_device_id uuid,p_device_key text,p_catches jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE v_user_id uuid; v_catch jsonb; v_fish_type integer; v_caught_at timestamptz; v_lat double precision; v_lon double precision; v_record_id text; v_inserted integer:=0; v_duplicates integer:=0; v_rows integer;
BEGIN
 IF p_device_id IS NULL OR p_device_key IS NULL OR length(p_device_key)<32 OR p_catches IS NULL OR jsonb_typeof(p_catches)<>'array' OR jsonb_array_length(p_catches) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid upload request'; END IF;
 SELECT d.user_id INTO v_user_id FROM public.devices d JOIN private.device_credentials c ON c.device_id=d.device_id WHERE d.device_id=p_device_id AND d.is_active=true AND d.user_id IS NOT NULL AND c.revoked_at IS NULL AND c.key_hash=encode(extensions.digest(p_device_key,'sha256'),'hex');
 IF v_user_id IS NULL THEN RAISE EXCEPTION 'Device authentication failed'; END IF;
 FOR v_catch IN SELECT value FROM jsonb_array_elements(p_catches) LOOP
 v_fish_type := (v_catch->>'fish_type_id')::integer; v_caught_at := (v_catch->>'caught_at')::timestamptz; v_lat := (v_catch->>'latitude')::double precision; v_lon := (v_catch->>'longitude')::double precision; v_record_id := v_catch->>'device_record_id';
 IF v_fish_type IS NULL OR v_caught_at IS NULL OR v_lat IS NULL OR v_lon IS NULL OR v_lat NOT BETWEEN -90 AND 90 OR v_lon NOT BETWEEN -180 AND 180 OR v_record_id IS NULL OR length(v_record_id) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION 'Invalid catch data'; END IF;
 INSERT INTO public.mycopy_fish_observations(fish_type_id,caught_at,latitude,longitude,device_id,user_id,registered_device_id) VALUES(v_fish_type,v_caught_at,v_lat,v_lon,v_record_id,v_user_id,p_device_id) ON CONFLICT(registered_device_id,device_id) WHERE registered_device_id IS NOT NULL AND device_id IS NOT NULL DO NOTHING;
 GET DIAGNOSTICS v_rows=ROW_COUNT;
 IF v_rows=1 THEN v_inserted:=v_inserted+1; ELSE v_duplicates:=v_duplicates+1; END IF;
 END LOOP;
 UPDATE public.devices SET last_upload_at=now() WHERE device_id=p_device_id;
 RETURN jsonb_build_object('ok',true,'inserted',v_inserted,'duplicates_skipped',v_duplicates);
END; $$;
CREATE OR REPLACE FUNCTION public.ingest_catch(p_device_id uuid,p_secret text,p_fish_type integer,p_caught_at timestamptz,p_lat double precision,p_lng double precision) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE d public.devices%ROWTYPE;
BEGIN
 SELECT * INTO d FROM public.devices WHERE device_id=p_device_id AND is_active=true AND secret_hash=encode(sha256(convert_to(p_secret,'utf8')),'hex');
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown device' USING ERRCODE='28000'; END IF;
 IF d.user_id IS NULL THEN RAISE EXCEPTION 'Device must be registered before uploading' USING ERRCODE='28000'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.mycopy_fish_types WHERE id=p_fish_type AND (created_by IS NULL OR created_by=d.user_id)) THEN RAISE EXCEPTION 'Unknown species'; END IF;
 INSERT INTO public.mycopy_fish_observations(fish_type_id,caught_at,latitude,longitude,device_id,registered_device_id,user_id) VALUES(p_fish_type,p_caught_at,p_lat,p_lng,p_device_id::text,d.device_id,d.user_id);
 UPDATE public.devices SET last_upload_at=now() WHERE device_id=d.device_id;
END; $$;
CREATE OR REPLACE FUNCTION public.get_settings(p_device_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE hdrs jsonb:=coalesce(nullif(current_setting('request.headers',true),''),'{}')::jsonb; sec text:=hdrs->>'x-device-secret'; s jsonb;
BEGIN
 IF sec IS NULL OR NOT EXISTS(SELECT 1 FROM public.devices WHERE device_id=p_device_id AND is_active AND user_id IS NOT NULL AND secret_hash=encode(sha256(convert_to(sec,'utf8')),'hex')) THEN RAISE EXCEPTION 'unknown device' USING ERRCODE='28000'; END IF;
 SELECT settings INTO s FROM public.device_settings WHERE device_id=p_device_id;
 RETURN coalesce(s,'{}'::jsonb)||jsonb_build_object('version',1,'device_id',p_device_id);
END; $$;
CREATE OR REPLACE FUNCTION public.load_settings(p_device_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE uid uuid:=auth.uid(); s jsonb;
BEGIN
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.devices WHERE device_id=p_device_id AND user_id=uid) THEN RETURN NULL; END IF;
 SELECT settings INTO s FROM public.device_settings WHERE device_id=p_device_id;
 IF s IS NULL THEN RETURN NULL; END IF;
 RETURN jsonb_set(s,'{wifi}',coalesce((SELECT jsonb_agg(jsonb_build_object('ssid',e->>'ssid','has_password',coalesce(e->>'password','')<>'')) FROM jsonb_array_elements(coalesce(s->'wifi','[]'::jsonb)) e),'[]'::jsonb));
END; $$;
CREATE OR REPLACE FUNCTION public.save_settings(p_device_id uuid,p_settings jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE uid uuid:=auth.uid(); old jsonb; new_wifi jsonb:='[]'::jsonb; w jsonb; oldpw text;
BEGIN
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.devices WHERE device_id=p_device_id AND user_id=uid) THEN RETURN jsonb_build_object('ok',false,'message','Device not found.'); END IF;
 SELECT settings INTO old FROM public.device_settings WHERE device_id=p_device_id;
 FOR w IN SELECT * FROM jsonb_array_elements(coalesce(p_settings->'wifi','[]'::jsonb)) LOOP
 IF coalesce(w->>'password','')='' AND old IS NOT NULL THEN SELECT o->>'password' INTO oldpw FROM jsonb_array_elements(coalesce(old->'wifi','[]'::jsonb)) o WHERE o->>'ssid'=w->>'ssid' LIMIT 1; w:=jsonb_set(w,'{password}',to_jsonb(coalesce(oldpw,''))); END IF;
 new_wifi:=new_wifi||jsonb_build_array(w);
 END LOOP;
 INSERT INTO public.device_settings(device_id,settings,updated_at) VALUES(p_device_id,jsonb_set(p_settings,'{wifi}',new_wifi),now()) ON CONFLICT(device_id) DO UPDATE SET settings=EXCLUDED.settings,updated_at=now();
 RETURN jsonb_build_object('ok',true);
END; $$;
CREATE OR REPLACE FUNCTION public.add_species(p_name text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
DECLARE uid uuid:=auth.uid(); n text; sid public.mycopy_fish_types.id%TYPE; cnt int;
BEGIN
 IF uid IS NULL THEN RETURN jsonb_build_object('ok',false,'message','Please sign in first.'); END IF;
 n:=regexp_replace(coalesce(p_name,''),'[[:cntrl:]<>"]','','g'); n:=left(btrim(regexp_replace(n,'\s+',' ','g')),30);
 IF n='' THEN RETURN jsonb_build_object('ok',false,'message','Enter a species name.'); END IF;
 SELECT id INTO sid FROM public.mycopy_fish_types WHERE (created_by IS NULL OR created_by=uid) AND (lower(species_of_fish)=lower(n) OR lower(species_of_fish)=lower(n)||' trout') ORDER BY created_by NULLS FIRST LIMIT 1;
 IF sid IS NULL THEN SELECT count(*) INTO cnt FROM public.mycopy_fish_types WHERE created_by=uid; IF cnt>=20 THEN RETURN jsonb_build_object('ok',false,'message','You can add up to 20 custom species.'); END IF; INSERT INTO public.mycopy_fish_types(species_of_fish,color_of_fish,created_by) VALUES(n,'Custom',uid) RETURNING id INTO sid; END IF;
 RETURN jsonb_build_object('ok',true,'id',sid,'name',(SELECT species_of_fish FROM public.mycopy_fish_types WHERE id=sid));
END; $$;
CREATE OR REPLACE FUNCTION public.pressure_cells(p_days integer DEFAULT 730) RETURNS TABLE(cell_lat double precision,cell_lng double precision,intensity double precision) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public','extensions' AS $$
 WITH c AS (SELECT floor(o.latitude/0.01) AS gy,floor(o.longitude/0.01) AS gx,count(*) AS catches,count(DISTINCT o.user_id) AS anglers FROM public.mycopy_fish_observations o JOIN public.users_data u ON u.user_id=o.user_id AND u.share_pressure WHERE o.user_id IS NOT NULL AND o.latitude IS NOT NULL AND o.longitude IS NOT NULL AND o.caught_at>now()-make_interval(days=>least(greatest(p_days,1),730)) GROUP BY 1,2), shown AS (SELECT * FROM c WHERE anglers>=3), scored AS (SELECT *,anglers*100+least(catches,anglers*10) AS score FROM shown) SELECT (gy+0.5)*0.01,(gx+0.5)*0.01,percent_rank() OVER (ORDER BY score) FROM scored;
$$;
