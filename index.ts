// Supabase Edge Function: notify Discord after an admin approves an application.
// Deploy with Supabase CLI from the dashboard/cloud environment; never expose secrets in frontend.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: corsHeaders });
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const webhook = Deno.env.get("DISCORD_WEBHOOK_URL");
    const roleId = Deno.env.get("DISCORD_APPLICATION_PING_ROLE_ID");
    if (!webhook) throw new Error("Discord notification is not configured.");

    const authHeader = req.headers.get("Authorization") || "";
    const userClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return new Response("Unauthorized", { status: 401, headers: corsHeaders });

    const adminClient = createClient(url, service);
    const { data: profile } = await adminClient.from("profiles").select("role").eq("id", user.id).single();
    if (profile?.role !== "admin") return new Response("Forbidden", { status: 403, headers: corsHeaders });

    const body = await req.json();
    const applicationId = String(body.application_id || "");
    if (!/^[0-9a-f-]{36}$/i.test(applicationId)) return new Response("Invalid application id", { status: 400, headers: corsHeaders });
    const { data: app, error } = await adminClient.from("applications")
      .select("id,application_type,payload,status,prefix,author_id,profiles(username)")
      .eq("id", applicationId).single();
    if (error || !app) return new Response("Application not found", { status: 404, headers: corsHeaders });
    if (app.status !== "approved") return new Response("Application is not approved", { status: 409, headers: corsHeaders });

    const typeLabels: Record<string,string> = { leadership: "Organisation Leadership", company: "Official Company", gang: "Gang Creation" };
    const applicant = (app as any).profiles?.username || "Community member";
    const subject = app.payload?.organisation || app.payload?.company_name || app.payload?.gang_name || typeLabels[app.application_type] || "Application";
    const mention = roleId ? `<@&${roleId}> ` : "";
    const message = {
      content: mention + "A San Verano application has been selected.",
      allowed_mentions: { parse: [], roles: roleId ? [roleId] : [] },
      embeds: [{
        title: "Application Approved",
        color: 0x7898ad,
        fields: [
          { name: "Application type", value: typeLabels[app.application_type] || app.application_type, inline: true },
          { name: "Applicant", value: applicant, inline: true },
          { name: "Selection", value: String(subject).slice(0, 200), inline: false },
          { name: "Assigned prefix", value: String(app.prefix || "Approved").slice(0, 100), inline: true },
        ],
        footer: { text: "San Verano Roleplay • Official Community Portal" },
        timestamp: new Date().toISOString(),
      }],
    };
    const discord = await fetch(webhook, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(message) });
    if (!discord.ok) throw new Error(`Discord webhook returned ${discord.status}`);
    return new Response(JSON.stringify({ success: true }), { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  } catch (err) {
    console.error(err);
    return new Response(JSON.stringify({ error: "Notification could not be delivered." }), { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }
});
