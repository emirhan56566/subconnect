/* Staging only. Intentionally disabled. Never put a secret/service-role key here.
   Use an isolated staging Supabase project, not the existing production project.
   Allow the exact staging page origin in GW_V2_ORIGIN and Auth redirects. */
window.GW_V2_CONFIG=Object.freeze({enabled:false,url:"",publishableKey:""});
