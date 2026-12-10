// Receives RevenueCat's "subscription changed" messages and updates the
// person's status in the database (apply_revenuecat_event).
//
// NOT DEPLOYED YET. It is deployed in stage 2, once RevenueCat exists:
//   1. In Supabase, add two secrets (Edge Functions > Secrets), never in code:
//        REVENUECAT_WEBHOOK_SECRET   a long random string you make up
//        (SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are already provided)
//   2. Deploy without the login check, because RevenueCat does not send one:
//        npx supabase functions deploy revenuecat-webhook --no-verify-jwt
//   3. In RevenueCat > Integrations > Webhooks, set the URL to
//        https://<project>.supabase.co/functions/v1/revenuecat-webhook
//      and the Authorization header value to the same secret string.
//   4. In the app, RevenueCat's app user id must be the person's login id.
//
// Safe by design: anyone can find the URL, so a request without the right
// secret is refused before anything is read.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });

  const secret = Deno.env.get('REVENUECAT_WEBHOOK_SECRET');
  const sent = req.headers.get('Authorization');
  // Accept the secret on its own or as "Bearer <secret>"
  if (!secret || !sent || (sent !== secret && sent !== `Bearer ${secret}`)) {
    return new Response('Unauthorized', { status: 401 });
  }

  let body: any;
  try {
    body = await req.json();
  } catch {
    return new Response('Bad request', { status: 400 });
  }
  if (!body?.event) return new Response('Bad request', { status: 400 });

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  );
  const { data, error } = await supabase.rpc('apply_revenuecat_event', { p_event: body.event });
  if (error) {
    // A non-200 answer makes RevenueCat try again later
    console.error('apply_revenuecat_event failed:', error.message);
    return new Response('Error', { status: 500 });
  }
  return new Response(JSON.stringify({ result: data }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
