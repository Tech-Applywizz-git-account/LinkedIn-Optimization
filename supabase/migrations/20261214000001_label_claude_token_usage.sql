-- Label usage rows according to the provider recorded in the model name.
-- The original shared function used the legacy source value "Azure OpenAI"
-- for every provider.

UPDATE public.azure_token_usage
SET source = 'Claude'
WHERE lower(coalesce(model, '')) LIKE 'claude-%';

CREATE OR REPLACE FUNCTION public.set_token_usage_provider_source()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF lower(coalesce(NEW.model, '')) LIKE 'claude-%' THEN
        NEW.source := 'Claude';
    ELSIF lower(coalesce(NEW.model, '')) LIKE 'gpt-%'
       OR lower(coalesce(NEW.model, '')) LIKE 'o%-'
       OR lower(coalesce(NEW.model, '')) LIKE '%openai%' THEN
        NEW.source := 'Azure OpenAI';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_token_usage_provider_source ON public.azure_token_usage;

CREATE TRIGGER set_token_usage_provider_source
BEFORE INSERT OR UPDATE OF model ON public.azure_token_usage
FOR EACH ROW
EXECUTE FUNCTION public.set_token_usage_provider_source();
