-- Keep Claude usage separate from the legacy Azure/OpenAI usage table.

BEGIN;

CREATE TABLE IF NOT EXISTS public.claude_token_usage
(LIKE public.azure_token_usage INCLUDING DEFAULTS INCLUDING CONSTRAINTS);

ALTER TABLE public.claude_token_usage
    ALTER COLUMN source SET DEFAULT 'Claude';

CREATE UNIQUE INDEX IF NOT EXISTS idx_claude_token_usage_dr_user_task_date
ON public.claude_token_usage (user_id, product, task_type, task_date)
WHERE product = 'digital_resume';

CREATE UNIQUE INDEX IF NOT EXISTS idx_claude_token_usage_li_email_task_date
ON public.claude_token_usage (email, product, task_type, task_date)
WHERE product = 'linkedin_optimization';

CREATE TABLE IF NOT EXISTS public.claude_token_usage_requests (
    azure_request_id text PRIMARY KEY,
    created_at timestamptz NOT NULL DEFAULT timezone('utc', now())
);

ALTER TABLE public.claude_token_usage ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.claude_token_usage_requests ENABLE ROW LEVEL SECURITY;

-- Move existing Claude rows out of the legacy Azure table. The target table
-- has the same schema and preserves the original aggregated token values.
INSERT INTO public.claude_token_usage (
    id, user_id, email, product, task_date, task_type, source, model,
    deployment_name, azure_request_id, total_input_tokens, total_output_tokens,
    total_completion_tokens, api_input_tokens_list, api_output_tokens_list,
    api_completion_tokens, response_time_ms, is_success, error_message, created_at
)
SELECT
    id, user_id, email, product, task_date, task_type, 'Claude', model,
    deployment_name, azure_request_id, total_input_tokens, total_output_tokens,
    total_completion_tokens, api_input_tokens_list, api_output_tokens_list,
    api_completion_tokens, response_time_ms, is_success, error_message, created_at
FROM public.azure_token_usage a
WHERE lower(coalesce(a.model, '')) LIKE 'claude-%'
  AND NOT EXISTS (
      SELECT 1
      FROM public.claude_token_usage c
      WHERE c.id = a.id
  );

DELETE FROM public.azure_token_usage a
WHERE lower(coalesce(a.model, '')) LIKE 'claude-%'
  AND EXISTS (
      SELECT 1
      FROM public.claude_token_usage c
      WHERE c.id = a.id
  );

CREATE OR REPLACE FUNCTION public.record_claude_token_usage(
    p_user_id uuid,
    p_email text,
    p_product text,
    p_task_type text,
    p_model text,
    p_deployment_name text,
    p_azure_request_id text,
    p_input_tokens integer,
    p_output_tokens integer,
    p_completion_tokens integer,
    p_response_time_ms integer,
    p_is_success boolean DEFAULT true,
    p_error_message text DEFAULT null,
    p_task_date date DEFAULT current_date
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
    v_inserted_request_id text;
    v_input integer := greatest(coalesce(p_input_tokens, 0), 0);
    v_output integer := greatest(coalesce(p_output_tokens, 0), 0);
    v_completion integer := greatest(coalesce(p_completion_tokens, 0), 0);
    v_email text := lower(trim(coalesce(p_email, '')));
    v_product text := lower(trim(coalesce(p_product, '')));
BEGIN
    IF p_azure_request_id IS NOT NULL AND length(trim(p_azure_request_id)) > 0 THEN
        INSERT INTO public.claude_token_usage_requests (azure_request_id)
        VALUES (trim(p_azure_request_id))
        ON CONFLICT (azure_request_id) DO NOTHING
        RETURNING azure_request_id INTO v_inserted_request_id;

        IF v_inserted_request_id IS NULL THEN
            RETURN;
        END IF;
    END IF;

    IF v_product = 'linkedin_optimization' OR p_user_id IS NULL THEN
        INSERT INTO public.claude_token_usage (
            user_id, email, product, task_date, task_type, source, model,
            deployment_name, azure_request_id, total_input_tokens,
            total_output_tokens, total_completion_tokens, api_input_tokens_list,
            api_output_tokens_list, api_completion_tokens, response_time_ms,
            is_success, error_message
        ) VALUES (
            NULL, v_email, 'linkedin_optimization', coalesce(p_task_date, current_date),
            p_task_type, 'Claude', p_model, p_deployment_name, p_azure_request_id,
            v_input, v_output, v_completion, v_input::text, v_output::text,
            v_completion::text, p_response_time_ms, coalesce(p_is_success, true),
            p_error_message
        )
        ON CONFLICT (email, product, task_type, task_date)
        WHERE product = 'linkedin_optimization'
        DO UPDATE SET
            source = 'Claude',
            model = excluded.model,
            deployment_name = excluded.deployment_name,
            azure_request_id = excluded.azure_request_id,
            total_input_tokens = public.claude_token_usage.total_input_tokens + excluded.total_input_tokens,
            total_output_tokens = public.claude_token_usage.total_output_tokens + excluded.total_output_tokens,
            total_completion_tokens = public.claude_token_usage.total_completion_tokens + excluded.total_completion_tokens,
            api_input_tokens_list = CASE WHEN public.claude_token_usage.api_input_tokens_list = '' THEN excluded.api_input_tokens_list ELSE public.claude_token_usage.api_input_tokens_list || ',' || excluded.api_input_tokens_list END,
            api_output_tokens_list = CASE WHEN public.claude_token_usage.api_output_tokens_list = '' THEN excluded.api_output_tokens_list ELSE public.claude_token_usage.api_output_tokens_list || ',' || excluded.api_output_tokens_list END,
            api_completion_tokens = CASE WHEN public.claude_token_usage.api_completion_tokens = '' THEN excluded.api_completion_tokens ELSE public.claude_token_usage.api_completion_tokens || ',' || excluded.api_completion_tokens END,
            response_time_ms = excluded.response_time_ms,
            is_success = excluded.is_success,
            error_message = excluded.error_message;
    ELSE
        INSERT INTO public.claude_token_usage (
            user_id, email, product, task_date, task_type, source, model,
            deployment_name, azure_request_id, total_input_tokens,
            total_output_tokens, total_completion_tokens, api_input_tokens_list,
            api_output_tokens_list, api_completion_tokens, response_time_ms,
            is_success, error_message
        ) VALUES (
            p_user_id, v_email, 'digital_resume', coalesce(p_task_date, current_date),
            p_task_type, 'Claude', p_model, p_deployment_name, p_azure_request_id,
            v_input, v_output, v_completion, v_input::text, v_output::text,
            v_completion::text, p_response_time_ms, coalesce(p_is_success, true),
            p_error_message
        )
        ON CONFLICT (user_id, product, task_type, task_date)
        WHERE product = 'digital_resume'
        DO UPDATE SET
            email = excluded.email,
            source = 'Claude',
            model = excluded.model,
            deployment_name = excluded.deployment_name,
            azure_request_id = excluded.azure_request_id,
            total_input_tokens = public.claude_token_usage.total_input_tokens + excluded.total_input_tokens,
            total_output_tokens = public.claude_token_usage.total_output_tokens + excluded.total_output_tokens,
            total_completion_tokens = public.claude_token_usage.total_completion_tokens + excluded.total_completion_tokens,
            api_input_tokens_list = CASE WHEN public.claude_token_usage.api_input_tokens_list = '' THEN excluded.api_input_tokens_list ELSE public.claude_token_usage.api_input_tokens_list || ',' || excluded.api_input_tokens_list END,
            api_output_tokens_list = CASE WHEN public.claude_token_usage.api_output_tokens_list = '' THEN excluded.api_output_tokens_list ELSE public.claude_token_usage.api_output_tokens_list || ',' || excluded.api_output_tokens_list END,
            api_completion_tokens = CASE WHEN public.claude_token_usage.api_completion_tokens = '' THEN excluded.api_completion_tokens ELSE public.claude_token_usage.api_completion_tokens || ',' || excluded.api_completion_tokens END,
            response_time_ms = excluded.response_time_ms,
            is_success = excluded.is_success,
            error_message = excluded.error_message;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.record_claude_token_usage(uuid, text, text, text, text, text, text, integer, integer, integer, integer, boolean, text, date) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_claude_token_usage(uuid, text, text, text, text, text, text, integer, integer, integer, integer, boolean, text, date) TO service_role;

COMMIT;
