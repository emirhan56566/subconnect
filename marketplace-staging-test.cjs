'use strict';
const fs=require('node:fs');
const assert=require('node:assert/strict');
const path=require('node:path');
const read=p=>fs.readFileSync(path.join(__dirname,p),'utf8');
const adapter=read('supabase/functions/gw-v2/ted-adapter.js').replace(/\nexport \{normalizeTed,normalizeBatch,sectorFor\};\s*$/,'');
const {normalizeTed,normalizeBatch}=new Function(adapter+'\nreturn {normalizeTed,normalizeBatch};')();
const now=Date.parse('2026-12-12T12:00:00Z');
const base={'publication-number':'123456-2026','notice-title':{deu:'Test Reinigung'},'buyer-country':['DEU'],'classification-cpv':['90910000'],'deadline-receipt-tender-date-lot':['2027-01-20']};
const cases=[
 ()=>assert.equal(normalizeTed(base,now).external_id,'123456-2026'),
 ()=>assert.equal(normalizeTed(base,now).title,'Test Reinigung'),
 ()=>assert.equal(normalizeTed(base,now).sector,'cleaning'),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':['2026-12-01']},now),null),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':null},now),null),
 ()=>assert.equal(normalizeTed({...base,'publication-number':'<script>'},now),null),
 ()=>assert.equal(normalizeBatch({notices:[base,base]},now).length,1),
 ()=>assert.equal(normalizeTed({fields:base},now).external_id,'123456-2026'),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':['2027-02-01','2027-01-20']},now).deadline,'2027-01-20T00:00:00.000Z'),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':['2026-12-31+02:00']},now).deadline,'2026-12-30T22:00:00.000Z'),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':['20261231']},now).deadline,'2026-12-31T00:00:00.000Z'),
 ()=>assert.equal(normalizeTed({...base,'deadline-receipt-tender-date-lot':['2027-02-31']},now),null),
 ()=>assert.throws(()=>normalizeBatch({results:[]},now))
];
cases.forEach(f=>f());
const ui=read('marketplace-staging.js');new Function(ui);
const dict=new Function(ui.slice(0,ui.indexOf('const sectors='))+'\nreturn L;')();
for(const [k,v] of Object.entries(dict))assert.ok(v.length===4&&v.every(s=>typeof s==='string'&&s.length),k);
const sql=read('docs/marketplace-v2-server-extension.sql'),edge=read('supabase/functions/gw-v2/index.ts');
const guards=[
 sql.includes('coalesce(j.company_id=c.id,false)'),
 sql.includes('revoke all on function public.gw_v2_public_jobs() from public,anon,authenticated'),
 edge.includes('p_actor:user.id'),
 edge.includes('GW_V2_STAGING_ENABLED")!=="true"'),
 edge.includes('equalSecret'),
 !edge.includes('"simulatePayment"')
];guards.forEach(v=>assert.equal(v,true));
console.log(cases.length+' TED fixture tests passed; '+Object.keys(dict).length+' translation keys have four nonempty entries; '+guards.length+' static checks passed; JS syntax valid.');
console.log('No real network, PostgreSQL, Auth, Edge runtime, browser or security integration test.');

const crmStart=ui.indexOf('const gwCandidateStates='),crmEnd=ui.indexOf('function gwCandidateResponseReview');
assert.ok(crmStart>=0&&crmEnd>crmStart);
const crm=new Function(ui.slice(crmStart,crmEnd)+'\nreturn {gwCandidateStatus,gwCandidateNeeds,gwCandidateHasResponse,gwCandidateFollowup};')();
const waiting={pipeline:'waiting',offers:[],actual_contacts:1,unread:0,tasks:[],contacts:[{response_due:'2026-12-15'}],capacity:'unknown'};
assert.ok(crm.gwCandidateNeeds(waiting,'2026-12-15').late);
assert.ok(!crm.gwCandidateNeeds({...waiting,pipeline:'declined'},'2026-12-15').late);
assert.equal(crm.gwCandidateStatus({...waiting,offers:[{}]}),'offer');
assert.equal(crm.gwCandidateStatus({...waiting,pipeline:'selected',offers:[{}]}),'selected');
assert.ok(crm.gwCandidateNeeds({...waiting,pipeline:'questions'},'2026-12-15').questions);
assert.ok(crm.gwCandidateNeeds({...waiting,unread:1},'2026-12-15').unread);
assert.ok(crm.gwCandidateNeeds({...waiting,offers:[{valid_until:'2026-12-14'}]},'2026-12-15').expiry);
assert.ok(ui.includes("gwCandidateFocus('status',status)"));
assert.ok(ui.includes("response:['partners','gw-partners-work']"));
console.log('9 candidate CRM status, advice and navigation checks passed.');

const newer={...waiting,id:'candidate-test',events:[],contacts:[{id:'2',contact_on:'2026-12-15',response_due:'2026-12-22'},{id:'1',contact_on:'2026-12-10',response_due:'2026-12-14'}]};
assert.ok(!crm.gwCandidateNeeds(newer,'2026-12-15').late);
assert.ok(!crm.gwCandidateHasResponse({...newer,pipeline:'reply'},null));
assert.ok(crm.gwCandidateHasResponse({...newer,events:[{kind:'incoming'}]},null));
assert.ok(crm.gwCandidateNeeds({...newer,followup:{due:'2026-12-15',task_id:'t'}},'2026-12-15').late);
assert.equal(crm.gwCandidateFollowup({...newer,followup:{due:'2026-12-15',task_id:'t'},tasks:[{id:'t',done_at:'2026-12-15'}]}),'');
assert.ok(crm.gwCandidateNeeds({...newer,offers:[{valid_until:'2026-12-20'}]},'2026-12-15').expiring);
console.log('6 candidate dossier reminder and evidence regression checks passed.');

const makePdf=new Function(ui.slice(ui.indexOf('function gwDraftPdf('),ui.indexOf('async function orderDocMakeExport('))+'\nreturn gwDraftPdf;')();
const pdf=makePdf([{title:'Leistungsverzeichnis (Prüfung)',body:'Größe, 1.234,00 € – geprüft\n'+('Zeile mit Umlauten: äöüß '.repeat(200)),revision:'1',numbers:{order_number:'AU-TEST'}}]);
assert.ok(pdf.startsWith('%PDF-1.4'));assert.ok(Number(pdf.match(/\/Count (\d+)/)[1])>1);assert.equal(pdf.slice(Number(pdf.match(/startxref\n(\d+)/)[1]),Number(pdf.match(/startxref\n(\d+)/)[1])+4),'xref');assert.throws(()=>makePdf([{title:'Тест',body:'abc'}]));console.log('4 internal PDF export checks passed.');
