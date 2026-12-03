-- Create the application profile after an Auth account is inserted.
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
-- Run the existing location trigger on new or changed coordinates. The table also has a generated location column; this overlap warrants testing before restoration.
CREATE TRIGGER trg_set_observation_location BEFORE INSERT OR UPDATE OF latitude, longitude ON public.mycopy_fish_observations FOR EACH ROW EXECUTE FUNCTION public.set_observation_location();
