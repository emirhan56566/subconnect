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
import {buildScan390} from '../integration/scan390/build.mjs';
buildScan390(out);
const html = readFileSync(join(root, 'marketplace-staging.html'), 'utf8').replace('</head>',()=>'<style>'+readFileSync(join(root,'workspace90.css'),'utf8')+readFileSync(join(root,'integration/work110.css'),'utf8')+readFileSync(join(root,'integration/fly120.css'),'utf8')+readFileSync(join(root,'integration/board140.css'),'utf8')+readFileSync(join(root,'integration/flow161.css'),'utf8')+readFileSync(join(root,'integration/close170.css'),'utf8')+readFileSync(join(root,'integration/master190.css'),'utf8')+readFileSync(join(root,'integration/desk220.css'),'utf8').replaceAll('#desk220',':is(#desk220,#money280,#auto350)')+readFileSync(join(root,'integration/money280.css'),'utf8')+readFileSync(join(root,'integration/auto350.css'),'utf8')+readFileSync(join(root,'integration/ops390.css'),'utf8')+readFileSync(join(root,'integration/vault430.css'),'utf8')+readFileSync(join(root,'integration/hub480.css'),'utf8')+readFileSync(join(root,'integration/live520.css'),'utf8')+readFileSync(join(root,'integration/occ656.css'),'utf8')+readFileSync(join(root,'integration/intake530.css'),'utf8')+readFileSync(join(root,'integration/orders540.css'),'utf8').replaceAll('#orders540',':is(#orders540,#crm550,#queue560)')+readFileSync(join(root,'integration/crm550.css'),'utf8')+readFileSync(join(root,'integration/guide560.css'),'utf8')+readFileSync(join(root,'integration/network580.css'),'utf8')+readFileSync(join(root,'integration/studio600.css'),'utf8')+readFileSync(join(root,'integration/growth640.css'),'utf8')+'</style></head>');
if (!html.includes('noindex,nofollow')) throw new Error('Missing staging robots directive');
const csp = "default-src 'none'; script-src 'self'; worker-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self' https://gewerkora-erp-staging.onrender.com " + project + " " + project.replace("https:","wss:") + "; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-src blob:; object-src 'none'";
import { processR25 } from './process-r25.mjs';
import {integrate,uiVersion} from "./../integration/mount.mjs";
import {help83} from './help83.mjs';
const script83 = Buffer.from(help83(processR25(readFileSync(join(root,'marketplace-staging.js'),'utf8'),readFileSync(join(root,'process-r25.js'),'utf8')),readFileSync(join(root,'invoice-help.js'),'utf8')+'\n'+readFileSync(join(root,'invoice-trial.js'),'utf8'))
.replace("if(tab==='erp_marketing')out=erpMailDomainPanel()", "if(tab==='erp_marketing')out='<gw-marketing></gw-marketing><details><summary>Bisherige Testkampagnen und Einwilligungen</summary>'+erpMailDomainPanel()")
.replace("refs.campaign_metrics||[])+out;", "refs.campaign_metrics||[])+out+'</details>';")
.replace("mgHidden('release_revision',pilotIntakeStatus.revision)", "gwMarketingConsent()+mgHidden('release_revision',pilotIntakeStatus.revision)")
.replace("const payload={...data,code:publicTestKey}", "const optedIn=document.getElementById('gw-source-ok')?.checked;const payload={...data,code:publicTestKey}")
.replace("return {id:r.id,guest:true,pilot:true", "if(optedIn&&ownerUuid(gwAdSource))void http('/rest/v1/rpc/gw_marketing_source',{p_job:r.id,p_ad:gwAdSource,p_code:publicTestKey},false).catch(()=>{});return {id:r.id,guest:true,pilot:true")
.replace("const erpApps=[","const erpApps=["+JSON.stringify([["r26_people","Benutzer & Rechte","⚙","Organisation"],["r26_team","Team & Freigaben","♟","Organisation"],["r26_jobs","Auftragsakten","▤","Organisation"],["r26_help","FAQ & Prozesse","?","Organisation"]]).slice(1,-1)+",")
.replaceAll("[['home','Meine Apps','▦'],","[['home','Meine Apps','▦'],"+JSON.stringify([["r26_jobs","Auftragsakten","▤"],["r26_team","Team & Freigaben","♟"],["r26_profile","Mein Konto","⚙"],["r26_help","FAQ & Prozesse","?"],["r26_learn","Einarbeitung","✓"]]).slice(1,-1)+",")
.replace("!['home','all','due',","!['r26_jobs','r26_team','r26_profile','r26_help','r26_learn','home','all','due',")
.replace("if(opsTab==='erp_chat'&&!opsCase)",`if(opsTab.startsWith('r26_')&&!opsCase){a.innerHTML=opTabs()+'<gw-team page="'+esc(opsTab)+'"></gw-team>';return;}if(opsTab==='erp_chat'&&!opsCase)`)
.replace("const allRows=await team('my_tasks');",`const allRows=await team('my_tasks');if(erpStaffPage.startsWith('r26_')){a.innerHTML=erpStaffNav(allRows)+'<gw-team page="'+esc(erpStaffPage)+'"></gw-team>';return;}`)
.replaceAll('Nur eigene Zuweisungen','Zugriff gemäß Rollenprofil')
.replace("let gwPrivateAccess='';","let gwPrivateAccess='',gwInviteCode='',gwInviteProfiles;")
.replace("if(location.hash==='#track')", "if(params.has('team_invite')){gwInviteCode=params.get('team_invite');view='staff_set_password'}if(location.hash==='#track')")
.replace("if(!ready){a.innerHTML=hero()", "if(view==='staff_set_password'&&!token){a.innerHTML='<gw-accept></gw-accept>';return}if(!ready){a.innerHTML=hero()")
.replace("let html=card('Mitarbeiter und Recherchekräfte'", "let html='<gw-invites></gw-invites>'+card('Bestehendes Konto zuordnen'")
.replace("Freigabe nur für bereits angelegte, bestätigte separate Testkonten. Keine Einladung oder Passwortvergabe über diese Oberfläche.", "Für bereits bestätigte separate Testkonten. Position und Zugriffe unter Benutzer & Rechte festlegen.")
.replace("const erpApps=[", "const erpApps=[['erp_hub27','Arbeitsübersicht','▦','Tagesgeschäft'],")
.replace("const erpCoreApps=[", "const erpCoreApps=[['erp_hub27','Arbeitsübersicht','▦'],")
.replace("if(opsTab.startsWith('r26_')", "if(opsTab==='erp_hub27'&&!opsCase){a.innerHTML=opTabs()+'<gw-hub></gw-hub>';return}if(opsTab.startsWith('r26_')")
.replace("html+=erpSection('budget',await gwProjectControlPanel(j.id))",`html+=erpSection('overview','<gw-hub job="'+esc(j.id)+'"></gw-hub>');html+=erpSection('budget',await gwProjectControlPanel(j.id))`)
.replace("const panel=await erpDashboard();","const panel='<gw-hub></gw-hub>'+await erpDashboard();")
.replace("area('internal_notes','Interne Notizen')+'</div><p class=\"muted\">Unbekannte Mengen", "area('internal_notes','Interne Notizen')+'<gw-trade-questions></gw-trade-questions></div><p class=\"muted\">Unbekannte Mengen")
.replace("oldArea('Leistungsbeschreibung','description',d.description);","oldArea('Leistungsbeschreibung','description',d.description)+'<gw-assist161></gw-assist161>';")
.replace('<span class="eyebrow">Warum Gewerkora?</span>', '<gw-profiles161></gw-profiles161><span class="eyebrow">Warum Gewerkora?</span>')
.replace('data-form="restored_step">','data-form="restored_step"><gw-project-draft></gw-project-draft>')
.replace('data-form="restored_sos">','data-form="restored_sos"><gw-project-draft></gw-project-draft>')
.replace("projectDraft={};publicTestKey='';publicTestPayload='';view='receipt'", "if(!requestReceipt?.text)gwFunnel('sent');clear27();projectDraft={};publicTestKey='';publicTestPayload='';view='receipt'")
.replace("projectDraft={};requestReceipt=null;try", "gwFunnel('off');clear27();projectDraft={};requestReceipt=null;try")
.replace(`'<div class="grid">'+(d.items.map(j=>catalogCard`, `'<div data-results27 class="grid">'+(d.items.map(j=>catalogCard`)
.replace("a.querySelector('select[name=sector]').value=catalogSector;","a.querySelector('select[name=sector]').value=catalogSector;catalog27(a,d.items);")
.replace('accept=".pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg" required></label>', 'accept=".pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg" required></label><p data-file27 role="status"></p>')
.replace("sha256:await gwFileHash(bytes)};","sha256:await gwFileHash(bytes)};if(gwFileData?.rows?.some(r=>r.sha256===data.sha256))throw Error('fileInvalid');")
.replace("erpSection('communication',gwCallHistoryPanel(callData)", `erpSection('communication','<gw-post job="'+esc(j.id)+'"></gw-post>'+gwCallHistoryPanel(callData)`)
.replace("const erpApps=[","const erpApps=[['erp_tenders55','Ausschreibungszentrale','▤','Tagesgeschäft'],['erp_cp','Unternehmenssteuerung','▥','Tagesgeschäft'],['erp_dev','Entwicklungszentrale','⚙','Organisation'],")
.replace("const erpCoreApps=[","const erpCoreApps=[['erp_tenders55','Ausschreibungszentrale','▤'],['erp_cp','Unternehmenssteuerung','▥'],['erp_dev','Entwicklungszentrale','⚙'],")
.replace("if(opsTab==='erp_hub27'",`if(opsTab==='erp_tenders55'&&!opsCase){a.innerHTML=opTabs()+'<gw-tenders55></gw-tenders55>';return}if(['erp_cp','erp_dev'].includes(opsTab)&&!opsCase){a.innerHTML=opTabs()+'<gw-cockpit '+(opsTab==='erp_dev'?'dev':'')+'></gw-cockpit>';return}if(opsTab==='erp_hub27'`)
.replace("<h1>Meine Anfragen</h1>","<h1>Meine Anfragen</h1><gw-bidder55></gw-bidder55>")
.replace("jobs=await rpc('market');a.innerHTML=hero()+", "jobs=await rpc('market');a.innerHTML=hero()+(!profile.owner?'<gw-bidder55></gw-bidder55>':'')+")
.replace("await gwPortalCustomerDocs(j.id);return",`await gwPortalCustomerDocs(j.id)+'<gw-supplement job="'+esc(j.id)+'"></gw-supplement>';return`)
.replaceAll('<gw-project-draft></gw-project-draft>','<gw-project-draft></gw-project-draft><gw-preflight></gw-preflight>')
.replace("else msg(result||'success')", "else if(!result&&view==='request')$('#notice').textContent='';else msg(result||'success')")
.replace("const erpApps=[","const erpApps=[['erp_81','Betriebszentrale','▣','Tagesgeschäft'],")
.replace("const erpCoreApps=[","const erpCoreApps=[['erp_81','Betriebszentrale','▣'],")
.replace("if(opsTab==='erp_home'&&!opsCase)", "if(opsTab==='erp_81'&&!opsCase){a.innerHTML=opTabs()+'<gw-operations81></gw-operations81>';return}if(opsTab==='erp_home'&&!opsCase)")
.replace("const erpCaseSections=[","const erpCaseSections=[['operations81','Betriebszentrale'],")
.replace("html+=erpOrderDocsPanel(j,p,dd,caseNums,lv);",`html+=erpOrderDocsPanel(j,p,dd,caseNums,lv);
 html+=erpSection('operations81',j.pilot?'Echte Anfragen bleiben im geschützten Hauptprozess.':'<details class="gw-ops81"><summary>Betriebszentrale für diese Akte öffnen</summary><div data-gw81="'+esc(j.id)+'"></div></details>');`)
.replace("render().catch(()=>msg('error',true));",()=>integrate(root)+"\n;"+readFileSync(join(root,'marketing.js'),'utf8')+"\n;"+readFileSync(join(root,'team-r26.js'),'utf8')+"\n;"+readFileSync(join(root,'staff-invite.js'),'utf8')+"\n;"+readFileSync(join(root,'work27.js'),'utf8')+"\n;"+readFileSync(join(root,'portal27.js'),'utf8')+"\n;"+readFileSync(join(root,'post29.js'),'utf8')+"\n;"+readFileSync(join(root,'reports.js'),'utf8')+"\n;"+readFileSync(join(root,'plan.js'),'utf8')+"\n;"+readFileSync(join(root,'cockpit.js'),'utf8')+"\n;"+readFileSync(join(root,'tenders.js'),'utf8')+"\nrender().catch(()=>msg('error',true));"));
import {modern90} from './modern90.mjs';
import {intake530} from './../integration/intake530.mjs';
const assembled=modern90(script83,readFileSync(join(root,'workspace90.js'),'utf8')+'\n'+readFileSync(join(root,'integration/finance100.js'),'utf8')+'\n'+readFileSync(join(root,'integration/work110.js'),'utf8')+'\n'+readFileSync(join(root,'integration/fly120.js'),'utf8')+'\n'+readFileSync(join(root,'integration/board140.js'),'utf8')+'\n'+readFileSync(join(root,'integration/flow161.js'),'utf8')+'\n'+readFileSync(join(root,'integration/close170.js'),'utf8')+'\n'+readFileSync(join(root,'integration/master190.js'),'utf8')+'\n'+readFileSync(join(root,'integration/desk220.js'),'utf8')+'\n'+readFileSync(join(root,'integration/money280.js'),'utf8')+'\n'+readFileSync(join(root,'integration/auto350.js'),'utf8')+'\n'+readFileSync(join(root,'integration/reader390.js'),'utf8')+'\n'+readFileSync(join(root,'integration/ops390.js'),'utf8')+'\n'+readFileSync(join(root,'integration/output400.js'),'utf8')+'\n'+readFileSync(join(root,'integration/layout430.js'),'utf8').replace('export function layout430','function layout430')+'\n'+readFileSync(join(root,'integration/vault430.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/logic480.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/hub480.js'),'utf8').replace('GEWERKORA · R480','GEWERKORA · '+uiVersion)+['germany','stream','live'].map(p=>'\n;'+readFileSync(join(root,'integration/'+p+'520.js'),'utf8').replace(' R520 &nbsp;', ' R640 &nbsp;')).join('')+'\n;'+readFileSync(join(root,'integration/occ656.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/orders540.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/crm550.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/guide560.js'),'utf8').replace(' R560 ·',' R640 ·')+'\n;'+readFileSync(join(root,'integration/network580.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/exchange600.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/studio600.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/control620.js'),'utf8')+'\n;'+readFileSync(join(root,'integration/growth640.js'),'utf8'))
const script=intake530(assembled,readFileSync(join(root,'integration/intake530.js'),'utf8'));
if(!script.includes('function guide560('))throw Error('Missing guide');
if(!script.includes('function crm550('))throw Error('Missing CRM');
if(!script.includes('function orders540('))throw Error('Missing order desk');
if(!script.includes('gw-marketing>')||!script.includes('gw_marketing_source')||!script.includes('gwMarketingSeed'))throw Error('Missing marketing module');
for(const anchor of ['<gw-hub job=', 'data-save530','gw-trade-questions></gw-trade-questions>','data-results27 class=',"customElements.define('gw-hub'",'fileSummary27(x.rows)'])if(!script.includes(anchor))throw Error('Missing R27 integration: '+anchor);
if(!script.includes("customElements.define('gw-post'")||!script.includes("gw_staff28")||script.toString().split('<gw-post job=').length!==3)throw Error('Missing R28/R29');
for(const anchor of ['<gw-tenders55>','<gw-bidder55>',"customElements.define('gw-tenders55'",'<gw-cockpit ','<gw-supplement job=','<gw-preflight>',"customElements.define('gw-cockpit'"])if(!script.includes(anchor))throw Error('Missing integration '+anchor)
const revision = createHash('sha256').update(uiVersion).update(readFileSync(join(root,'integration/quality650.css'))).update(html).update(script).digest('hex').slice(0,16);
const release = '2027-01-01-'+uiVersion+'-ONLINE';
const scriptFile = 'marketplace-staging-' + revision + '.js';
if (!html.includes('src="marketplace-staging.js"')) throw new Error('Missing staging script tag');
const inlinePage = html.replace('<title>Gewerkora | Staging</title>','<title>Gewerkora | Fachbetriebe finden und Projekte anfragen · Testumgebung</title><meta name="description" content="Projekt beschreiben, Anfragen verwalten und Angebote von Fachbetrieben prüfen. Gewerkora Testumgebung."><link rel="preload" as="script" href="'+scriptFile+'">').replace('<meta charset="utf-8">', '<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + csp + '">').replace('src="marketplace-staging.js"','src="'+scriptFile+'"').replace('</head>','<meta name="gw-release" content="'+release+'-'+revision+'"></head>');
// One content-addressed stylesheet shared across every entry. Retain style order.
const styles=[...inlinePage.matchAll(/<style>([\s\S]*?)<\/style>/g)].map(m=>m[1])
if(!styles.length)throw Error('Missing styles')
const css=styles.join('\n')+'\n'+readFileSync(join(root,'integration/quality650.css'),'utf8')
const styleFile='workspace-'+createHash('sha256').update(css).digest('hex').slice(0,16)+'.css'
const page=inlinePage.replace(/<style>[\s\S]*?<\/style>/g,'').replace('</head>','<link rel="stylesheet" href="'+styleFile+'"><link rel="preload" as="script" href="marketplace-staging-config.js"></head>')
writeFileSync(join(out,styleFile),css)
if (inlinePage === html) throw new Error('Cannot apply staging CSP');
writeFileSync(join(out,'index.html'), page);
writeFileSync(join(out,uiVersion.toLowerCase()+'-online.html'),page);
writeFileSync(join(out,'r280-online.html'),page);
writeFileSync(join(out,'r220-online.html'),page);
writeFileSync(join(out,'r190-online.html'),page);
writeFileSync(join(out,'r170-online.html'),page);
writeFileSync(join(out,'r161-online.html'),page);
writeFileSync(join(out,'r141-online.html'),page);
writeFileSync(join(out,'r140-online.html'),page);
writeFileSync(join(out,'r90-online.html'), page);
writeFileSync(join(out,'erp.html'), page);
writeFileSync(join(out,'workflows.html'), page);
writeFileSync(join(out,'pruefzentrale.html'), page);
writeFileSync(join(out,'kunden.html'),page);
for(const path of ['r640-online.html','r620-online.html','vertrieb.html','regelwerk.html','r600-online.html','finanzcenter.html','postfach.html','r580-online.html','vergabe.html','dokumente.html','r560-online.html','fachbetriebe.html','personalplanung.html','prozessfristen.html'])writeFileSync(join(out,path),page);
writeFileSync(join(out,'r550-online.html'),page);
writeFileSync(join(out,'r540-online.html'),page);
writeFileSync(join(out,'r530-online.html'),page);
writeFileSync(join(out,'auftraege.html'),page);
writeFileSync(join(out,'r520-online.html'),page);
writeFileSync(join(out,'r480-online.html'),page);
writeFileSync(join(out,'live.html'),page);
writeFileSync(join(out,'r660-online.html'),page);
writeFileSync(join(out,'r656-online.html'),page);
writeFileSync(join(out,'r650-online.html'),page);
writeFileSync(join(out,'r430-online.html'),page);
writeFileSync(join(out,'zentrale.html'),page);
writeFileSync(join(out,'r400-online.html'),page);
writeFileSync(join(out,'r390-online.html'),page);
writeFileSync(join(out,'r350-online.html'),page);
writeFileSync(join(out,'erp-20261222-r90.html'),page);
writeFileSync(join(out,'marketplace-staging.html'), page);
writeFileSync(join(out,'marketplace-staging.js'),script);
writeFileSync(join(out,scriptFile),script);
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
writeFileSync(join(out,'erp-20261220-r25.html'),page);
writeFileSync(join(out,'erp-20261220-r26.html'),page);
writeFileSync(join(out,'erp-20261220-r26-13.html'),page);
writeFileSync(join(out,'erp-20261220-r26-14.html'),page);
writeFileSync(join(out,'erp-20261220-r27.html'),page);
writeFileSync(join(out,'erp-20261220-r28.html'),page);
writeFileSync(join(out,'erp-20261220-r29.html'),page);
writeFileSync(join(out,'erp-20261220-r29-1.html'),page);
writeFileSync(join(out,'erp-20261221-r30.html'),page);
writeFileSync(join(out,'erp-20261221-r40.html'),page);
writeFileSync(join(out,'erp-20261221-r55.html'),page);
writeFileSync(join(out,'erp-20261221-r55-1.html'),page);
writeFileSync(join(out,'erp-20261221-r55-1b.html'),page);
writeFileSync(join(out,'erp-20261221-r80.html'),page);
writeFileSync(join(out,'erp-20261222-r82.html'),page);
writeFileSync(join(out,'erp-20261222-r83.html'),page);
writeFileSync(join(out,'erp-20261222-r83-rechnung.html'),page);
writeFileSync(join(out,'marketplace-staging-config.js'),'window.GW_V2_CONFIG=Object.freeze('+JSON.stringify({enabled:true,url:project,publishableKey:key,cloud:true,hosted:true})+');\n');
writeFileSync(join(out,'robots.txt'),'User-agent: *\nDisallow: /\n');
console.log('Built dedicated Gewerkora staging frontend (versioned assets and independent release entry).');





import {qa29} from './qa29.mjs'
const qa=qa29(['team-r26.js','post29.js'].map(x=>readFileSync(join(root,x),'utf8')).join('\n;'),revision)
writeFileSync(join(out,'test-r29.html'),qa.html)
writeFileSync(join(out,'qa-'+revision+'.js'),qa.js)
import {smoke} from './qa-cockpit.mjs'
const checks=smoke(['reports.js','plan.js','cockpit.js'].map(x=>readFileSync(join(root,x),'utf8')).join('\n;'),revision)
writeFileSync(join(out,'test-cockpit.html'),checks.html)
writeFileSync(join(out,'checks-'+revision+'.js'),checks.js)
import {qa55} from './qa55.mjs'
const t55=qa55(readFileSync(join(root,'tenders.js'),'utf8'),revision)
writeFileSync(join(out,'test-r55.html'),t55.html)
writeFileSync(join(out,'tender-test-'+revision+'.js'),t55.js)
import {documentsQA} from './qa-documents.mjs'
const docsQA=documentsQA(script.toString(),revision)
writeFileSync(join(out,'test-documents.html'),docsQA.html)
writeFileSync(join(out,'docs-test-'+revision+'.js'),docsQA.js)
