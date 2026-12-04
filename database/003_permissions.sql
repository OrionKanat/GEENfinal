-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.users_data ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.users_data FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.users_data TO service_role;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.users_data TO authenticated;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.devices FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.devices TO service_role;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.devices TO authenticated;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.mycopy_fish_types ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.mycopy_fish_types FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.mycopy_fish_types TO service_role;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.mycopy_fish_types TO authenticated;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.mycopy_fish_types TO anon;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.mycopy_fish_observations ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.mycopy_fish_observations FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.mycopy_fish_observations TO service_role;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.mycopy_fish_observations TO authenticated;
-- Allow table-level reads; row policies determine visible records.
GRANT SELECT ON TABLE public.mycopy_fish_observations TO anon;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.claim_attempts ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.claim_attempts FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.claim_attempts TO service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.claim_attempts TO anon, authenticated;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE public.device_settings ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE public.device_settings FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.device_settings TO service_role;
-- Restore the captured table-level privileges; RLS still applies to ordinary client roles.
GRANT ALL ON TABLE public.device_settings TO anon, authenticated;
-- Enable RLS so table access also requires an applicable row policy.
ALTER TABLE private.device_credentials ENABLE ROW LEVEL SECURITY;
-- Clear existing grants before restoring the captured access rules.
REVOKE ALL ON TABLE private.device_credentials FROM PUBLIC, anon, authenticated, service_role;
-- Restrict access to the private credential namespace.
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated, service_role;
-- Reset map view privileges.
REVOKE ALL ON public.public_points FROM PUBLIC, anon, authenticated, service_role;
-- Restore authenticated and server role privileges on the security-invoker view.
GRANT ALL ON public.public_points TO authenticated, service_role;
-- Restore captured privileges on the species ID sequence.
GRANT ALL ON SEQUENCE public.mycopy_fish_types_id_seq TO anon, authenticated, service_role;
-- Define which rows authenticated callers may read.
CREATE POLICY "Users view own profile" ON public.users_data FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
-- Define which rows authenticated callers may read.
CREATE POLICY "Users view own devices" ON public.devices FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);
-- Define which rows authenticated callers may read.
CREATE POLICY "Read standard and own fish types" ON public.mycopy_fish_types FOR SELECT TO authenticated USING (created_by IS NULL OR created_by = (SELECT auth.uid()));
-- Define which rows authenticated callers may read.
CREATE POLICY "Read own observations" ON public.mycopy_fish_observations FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO PUBLIC, anon, authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.set_observation_location() FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.set_observation_location() TO PUBLIC, anon, authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.claim_device(text) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.claim_device(text) TO authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.save_settings(uuid,jsonb) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.save_settings(uuid,jsonb) TO authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.load_settings(uuid) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.load_settings(uuid) TO authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.add_species(text) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.add_species(text) TO authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.ingest_catch(uuid,text,integer,timestamp with time zone,double precision,double precision) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.ingest_catch(uuid,text,integer,timestamp with time zone,double precision,double precision) TO anon, authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.get_settings(uuid) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.get_settings(uuid) TO anon, authenticated, service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.provision_device(text) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.provision_device(text) TO service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.ingest_device_catches(uuid,text,jsonb) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.ingest_device_catches(uuid,text,jsonb) TO service_role;
-- Remove default function execution privileges before granting intended roles.
REVOKE ALL ON FUNCTION public.pressure_cells(integer) FROM PUBLIC, anon, authenticated, service_role;
-- Restore the captured RPC execution roles; SECURITY DEFINER functions rely on their own authorization checks.
GRANT EXECUTE ON FUNCTION public.pressure_cells(integer) TO authenticated, service_role;
