// Static build for a dedicated staging hostname. Never publish the repository root.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
const root = fileURLToPath(new URL('../', import.meta.url));
const out = join(root, 'staging-public');
const project = 'https://oyyvkppkqtermfzqbbeb.supabase.co';
const key = (process.env.GW_PUBLIC_SUPABASE_KEY || '').trim();
if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) {
  throw new Error('Set GW_PUBLIC_SUPABASE_KEY to the staging Publishable Key only.');
}
mkdirSync(out, { recursive: true });
const html = readFileSync(join(root, 'marketplace-staging.html'), 'utf8');
if (!html.includes('noindex,nofollow')) throw new Error('Missing staging robots directive');
const csp = "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src " + project + "; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-src blob:; object-src 'none'";
const script = Buffer.from(readFileSync(join(root,'marketplace-staging.js'),'utf8')
.replace("if(tab==='erp_marketing')out=erpMailDomainPanel()", "if(tab==='erp_marketing')out='<gw-marketing></gw-marketing><details><summary>Bisherige Testkampagnen und Einwilligungen</summary>'+erpMailDomainPanel()")
.replace("refs.campaign_metrics||[])+out;", "refs.campaign_metrics||[])+out+'</details>';")
.replace("mgHidden('release_revision',pilotIntakeStatus.revision)", "gwMarketingConsent()+mgHidden('release_revision',pilotIntakeStatus.revision)")
.replace("const payload={...data,code:publicTestKey}", "const optedIn=document.getElementById('gw-source-ok')?.checked;const payload={...data,code:publicTestKey}")
.replace("return {id:r.id,guest:true,pilot:true", "if(optedIn&&ownerUuid(gwAdSource))void http('/rest/v1/rpc/gw_marketing_source',{p_job:r.id,p_ad:gwAdSource,p_code:publicTestKey},false).catch(()=>{});return {id:r.id,guest:true,pilot:true")
.replace("render().catch(()=>msg('error',true));",()=>readFileSync(join(root,'marketing.js'),'utf8')+"\nrender().catch(()=>msg('error',true));"));
if(!script.includes('gw-marketing>')||!script.includes('gw_marketing_source')||!script.includes('gwMarketingSeed'))throw Error('Missing marketing module');
const adminScript = readFileSync(join(root,'admin-users.js'));
const revision = createHash('sha256').update(html).update(script).update(adminScript).digest('hex').slice(0,16);
const release = '2026-12-19-admin-users';
const scriptFile = 'marketplace-staging-' + revision + '.js';
const adminScriptFile = 'admin-users-' + revision + '.js';
if (!html.includes('src="marketplace-staging.js"')) throw new Error('Missing staging script tag');
const page = html.replace('<meta charset="utf-8">', '<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + csp + '">').replace('src="marketplace-staging.js"','src="'+scriptFile+'"').replace('src="admin-users.js"','src="'+adminScriptFile+'"').replace('</head>','<meta name="gw-release" content="'+release+'-'+revision+'"></head>');
if (page === html) throw new Error('Cannot apply staging CSP');
writeFileSync(join(out,'index.html'), page);
writeFileSync(join(out,'marketplace-staging.html'), page);
writeFileSync(join(out,'marketplace-staging.js'),script);
writeFileSync(join(out,scriptFile),script);
writeFileSync(join(out,adminScriptFile),adminScript);
writeFileSync(join(out,'admin-users.js'),adminScript);
const passwordScript=readFileSync(join(root,'account-password.js'));
const passwordFile='account-password-'+createHash('sha256').update(passwordScript).digest('hex').slice(0,16)+'.js';
writeFileSync(join(out,passwordFile),passwordScript);
writeFileSync(join(out,'account-password.html'),readFileSync(join(root,'account-password.html'),'utf8').replace('src="account-password.js"','src="'+passwordFile+'"'));
// A new entry path bypasses old cached HTML as well as old cached JS.
writeFileSync(join(out,'erp-20261214-r3.html'),page);
writeFileSync(join(out,'erp-20261214-r4.html'),page);
writeFileSync(join(out,'erp-20261215-r5.html'),page);
writeFileSync(join(out,'erp-20261215-r6.html'),page);
writeFileSync(join(out,'erp-20261215-r7.html'),page);
writeFileSync(join(out,'erp-20261215-r8.html'),page);
writeFileSync(join(out,'erp-20261216-r9.html'),page);
writeFileSync(join(out,'erp-20261216-r10.html'),page);
writeFileSync(join(out,'erp-20261216-r11.html'),page);
writeFileSync(join(out,'erp-20261216-r12.html'),page);
writeFileSync(join(out,'erp-20261216-r13.html'),page);
writeFileSync(join(out,'erp-20261216-r14.html'),page);
writeFileSync(join(out,'erp-20261216-r15.html'),page);
writeFileSync(join(out,'erp-20261216-r16.html'),page);
writeFileSync(join(out,'erp-20261216-r17.html'),page);
writeFileSync(join(out,'erp-20261216-r18.html'),page);
writeFileSync(join(out,'erp-20261216-r19.html'),page);
writeFileSync(join(out,'erp-20261216-r20.html'),page);
writeFileSync(join(out,'erp-20261216-r21.html'),page);
writeFileSync(join(out,'erp-20261217-r22.html'),page);
writeFileSync(join(out,'erp-20261217-r23.html'),page);
writeFileSync(join(out,'erp-20261218-r24.html'),page);
writeFileSync(join(out,'erp-20261219-admin-users.html'),page);
writeFileSync(join(out,'marketplace-staging-config.js'),'window.GW_V2_CONFIG=Object.freeze('+JSON.stringify({enabled:true,url:project,publishableKey:key,cloud:true,hosted:true})+');\n');
writeFileSync(join(out,'robots.txt'),'User-agent: *\nDisallow: /\n');
console.log('Built dedicated Gewerkora staging frontend (versioned assets and independent release entry).');
