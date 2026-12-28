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

const sliceFn=(start,end,name)=>new Function(ui.slice(ui.indexOf(start),ui.indexOf(end))+'\nreturn '+name+';')();
const coverage=sliceFn('function gwOfferCoverage(','function gwOfferCoveragePanel(','gwOfferCoverage');
const counted=coverage([{position:1,status:'included',price:'12.50'},{position:2,status:'partial',price:''},{position:3,status:'excluded',price:'0.00'}],4);
assert.equal(counted.included,1);assert.equal(counted.partial,1);assert.equal(counted.excluded,1);assert.equal(counted.unknown,1);assert.equal(counted.priced,2);
const capacity=sliceFn('function gwCapacityWeek(','function gwCapacityPanel(','gwCapacityWeek');
const week=capacity([{active:true,id:'a',display_name:'Test',weekly_minutes:2400}],[{staff_id:'a',shift_on:'2026-12-14',start_min:540,end_min:1020},{staff_id:'a',shift_on:'2026-12-15',start_min:540,end_min:1020,cancelled:true}],[{staff_id:'a',state:'approved',kind:'leave',start_on:'2026-12-14',end_on:'2026-12-14'}],'2026-12-15');
assert.equal(week.days[0],'2026-12-14');assert.equal(week.rows[0].total,480);assert.equal(week.rows[0].conflict,true);
const taskQueue=sliceFn('function gwTaskQueueRows(','function gwTaskQueue(','gwTaskQueueRows');
const queue=[{title:'Fiktiv A',due_on:'2026-12-14'},{title:'Fiktiv B',due_on:'2026-12-16'},{title:'Fiktiv C',done_at:'2026-12-14',due_on:'2026-12-14'},{title:'Fiktiv D'}];
assert.equal(taskQueue(queue,'due','','2026-12-15').length,1);assert.equal(taskQueue(queue,'undated','','2026-12-15')[0].title,'Fiktiv D');assert.equal(taskQueue(queue,'open','fiktiv b','2026-12-15').length,1);
const makeIcs=sliceFn('const gwCalendarLabels=','function gwCalendarExport(','gwCalendarIcs');
const ics=makeIcs([{due_on:'2026-12-31',kind:'project_control',title:'Private project title',job_id:'private-id'},{due_on:'2027-01-01',kind:'task'},{due_on:'2026-12-32',kind:'task'}],'2026-12','20261215T000000Z');
assert.ok(ics.includes('DTEND;VALUE=DATE:20270101'));assert.ok(ics.includes('SUMMARY:Gewerkora - Projekttermin'));assert.equal((ics.match(/BEGIN:VEVENT/g)||[]).length,1);assert.ok(!ics.includes('Private project title')&&!ics.includes('private-id'));
assert.ok(ui.includes('gw_erp_project_control_write'));assert.ok(ui.includes('gw_erp_portal_docs_customer_write'));assert.ok(ui.includes('gw_erp_customer_history'));
console.log('18 ERP R8 coverage, staffing, task, privacy export and module integration checks passed.');

(async()=>{
 const send=new Function(read('supabase/functions/gw-v2/receipt-mail.js') .replace('export async function','async function').replace('export function receiptWithStatusCode','function receiptWithStatusCode')+'\nreturn sendTestReceipt;')();
 const job='00000000-0000-4000-8000-000000000001';let claimed=false,finished=null,requests=0;
 const rpc=async(name,p)=>{assert.equal(p.p_job,job);if(name==='gw_receipt_mail_claim'){if(claimed)return {claimed:false};claimed=true;return {claimed:true,job_id:job,recipient:'fixture@example.invalid',subject:'Fixture',text:'Fiktiv',html:'<p>Fiktiv</p>'};}assert.equal(name,'gw_receipt_mail_finish');finished=p;return {recorded:true};};
 const fake=async(url,opt)=>{requests++;assert.equal(url,'https://api.resend.com/emails');assert.equal(opt.headers['Idempotency-Key'],'gw-test-receipt/'+job);assert.deepEqual(JSON.parse(opt.body).to,['fixture@example.invalid']);return {ok:true,status:200,json:async()=>({id:'fixture-id'})};};
 assert.equal(await send(job,rpc,'fixture-key',fake),'accepted');assert.equal(finished.p_provider_id,'fixture-id');assert.equal(await send(job,rpc,'fixture-key',fake),'not_claimed');assert.equal(requests,1);
 claimed=false;assert.equal(await send(job,rpc,'',fake),'failed');assert.equal(finished.p_error,'missing_key');assert.equal(requests,1);
 claimed=false;assert.equal(await send(job,rpc,'fixture-key',async()=>({ok:false,status:403})),'failed');assert.equal(finished.p_error,'provider_rejected');
 claimed=false;assert.equal(await send(job,rpc,'fixture-key',async()=>{throw Error('timeout');}),'unknown');assert.equal(finished.p_error,'transport_unknown');
 claimed=false;const code='ab'.repeat(32);let deliveredBody;
 assert.equal(await send(job,rpc,'fixture-key',async(url,opt)=>{deliveredBody=JSON.parse(opt.body);return {ok:true,status:200,json:async()=>({id:'fixture-code-id'})};},code),'accepted');
 assert.ok(deliveredBody.text.includes(code)&&deliveredBody.html.includes(code));
 assert.ok(deliveredBody.html.includes('https://gewerkora.com/#track')&&deliveredBody.text.includes('30 Tage'));
 assert.ok(!deliveredBody.subject.includes(code)&&!JSON.stringify(finished).includes(code));
 claimed=false;assert.equal(await send(job,rpc,'fixture-key',async(url,opt)=>{const body=JSON.parse(opt.body);assert.ok(!body.html.includes('<script>'));return {ok:true,status:200,json:async()=>({id:'fixture-invalid-code'})};},'<script>'),'accepted');
 console.log('Receipt mail: recipient, idempotency, failure handling and private status code checks passed.');
})().catch(e=>{console.error(e);process.exitCode=1;});

const capSeverity=sliceFn('function gwCapacitySeverity(','function gwCapacityMeter(','gwCapacitySeverity');
for(const [v,expected] of [[0,'ok'],[69,'ok'],[70,'watch'],[85,'high'],[95,'critical'],[100,'critical'],[null,'unknown']])assert.equal(capSeverity(v,100),expected);
assert.ok(ui.includes('gw_erp_capacity_read')&&ui.includes('gw_erp_capacity_record'));
console.log('Infrastructure capacity threshold checks passed.');

const capacityPlan=sliceFn('function gwCapacityPlan(','let gwCapacityInputs=','gwCapacityPlan');
assert.deepEqual(capacityPlan(1000,3,20,30,0),{total:3000,daily:100,success:200,max:1000,percent:100,over:false});
assert.equal(capacityPlan(1000,3,20,28,0).over,true);
assert.equal(capacityPlan(1000,3,20,30,1).over,true);
assert.equal(capacityPlan(500,3,20,30,0).max,1000);
assert.equal(capacityPlan(3001,1,20,31,0).over,true);
assert.equal(capacityPlan(0,1,20,31,0).over,false);
assert.equal(capacityPlan(-1,1,20,30,0),null);
assert.equal(capacityPlan(100,2,20,30,0),null);
const backupAge=sliceFn('function gwCapacityBackupAge(','const gwCapacityBackupTypes=','gwCapacityBackupAge');
assert.equal(backupAge('2026-12-15','2026-12-16'),1);
assert.equal(backupAge('2026-12-17','2026-12-16'),null);
assert.equal(backupAge(null,'2026-12-16'),null);
console.log('Capacity planning and backup age checks passed.');

const forecast=sliceFn('function gwCapacityForecast(','function gwCapacityTrend(','gwCapacityForecast');
assert.equal(forecast([],'2026-12-16T00:00:00Z',45500000),null);
const fixtureTrend=[1,3,5,8].map(n=>({measured_at:'2026-12-'+String(n).padStart(2,'0')+'T00:00:00Z',database_bytes:50000000+n*1000000}));
assert.equal(forecast(fixtureTrend,'2026-12-16T00:00:00Z',66000000).daysTo85,359);
console.log('Growth projection checks passed.');

const commissionQuote=sliceFn('function gwCommissionQuote(','const gwCommissionEu=','gwCommissionQuote');
const tariff=[[500000,40000],[1000000,60000],[2500000,137500],[5000000,262500],[10000000,500000],[25000000,1187500],[50000000,2250000],[100000000,4250000]];
for(const [amount,fee] of tariff)assert.equal(commissionQuote(tariff,amount),BigInt(fee));
assert.equal(commissionQuote(tariff,750000),50000n);
assert.equal(commissionQuote(tariff,1750000),98750n);
assert.equal(commissionQuote(tariff,499999),null);
assert.equal(commissionQuote(tariff,100000001),null);
assert.equal(commissionQuote(tariff,null),null);
assert.equal(commissionQuote([[100,10],[200,15]],110),11n);
assert.ok(ui.includes('gw_erp_commission_plan_write')&&ui.includes('gw_erp_commission_tariff_write')&&ui.includes('data-gw-commission-adopt'));
console.log('15 commission tariff, interpolation, rounding and integration checks passed.');

// R21 – deterministic, network-free conversation data/queue fixtures.
(async()=>{
 const source=ui.slice(ui.indexOf('/* R21 · Gewerkora call assistant.'),ui.indexOf('function gwQuickShow(){'));
 assert.ok(source.length>10000);
 const fixture=`
 const document={addEventListener(){},getElementById(){return null}},window={addEventListener(){}};
 const opsCase='fixture-job',profile={owner:true},ownerSessionReady=true;
 const calls=[];let fail=false;
 const ownerSessionCheck=async()=>{};
 const ownerActionRpc=async(name,p)=>{calls.push({name,p});if(fail)throw Error('fixture network error');return {recorded:true,internal_only:true,external_action:false,id:'session',revision:String(Number(p.p_expected)+1),status:p.p_section==='lv'?'pending':'applied',base:p.p_section==='lv'?p.p_base:'9',detail:p.p_section==='lv'?'Missing description':''};};
 const gwOrderAmountCents=v=>{if(!/^\\d{1,9}(\\.\\d{1,2})?$/.test(String(v)))throw Error('invalid');const [a,b='']=String(v).split('.');return String(BigInt(a)*100n+BigInt(b.padEnd(2,'0')));};
 `;
 const c=new Function(fixture+source+'\nreturn {gwCallBudgetData,gwCallDraftValue,gwCallRevision,gwCallExtraNotes,gwCallSaveData,gwCallStatuses,gwCallSectionName,gwCallRpc,calls,context(c){gwCallCtx=c;},fail(v){fail=v;}};')();
 assert.deepEqual(c.gwCallBudgetData({mode:'range',min:'10000',max:'12000.50',basis:'net',start:'2027-01-02',confirmed:'on'}),{mode:'range',min_cents:'1000000',max_cents:'1200050',basis:'net',financial_notes:'',start:'2027-01-02',end:'',latest_start:'',offer_due:'',timing:'',reason:'',confirmed_on:'',confirmed:false});
 assert.equal(c.gwCallBudgetData({mode:'open',min:'10000',basis:'net'}).min_cents,'');
 assert.equal(c.gwCallBudgetData({mode:'fixed',min:'123.45',max:'500'}).max_cents,'');
 const d={contact:{revision:'3',value:{name:'Fiktiv'}},lv:{revision:'4',value:null},budget:{revision:'5',payload:{}},schedule:{revision:'6',value:{}},session:{id:'session',revision:'1',payload:{}}};
 const ctx={job:'fixture-job',data:d};c.context(ctx);
 assert.equal(c.gwCallRevision(d,'lv'),'4');assert.equal(c.gwCallRevision(d,'schedule'),'6');
 assert.deepEqual(c.gwCallDraftValue(d,'contact',d.contact.value),{name:'Fiktiv'});
 const contact=await c.gwCallSaveData(ctx,'contact',{name:'Fiktive Testperson'},'3');assert.equal(contact.status,'applied');assert.equal(d.contact.revision,'9');assert.equal(d.session.revision,'2');assert.equal(c.calls[0].name,'gw_erp_call_write');assert.equal(c.calls[0].p.p_base,'3');assert.equal(c.calls[0].p.p_expected,'1');
 const lv=await c.gwCallSaveData(ctx,'lv',{description:'',positions:[]},'4');assert.equal(lv.status,'pending');assert.equal(d.lv.revision,'4');assert.equal(d.session.revision,'3');assert.deepEqual(c.gwCallDraftValue(d,'lv',{}),{description:'',positions:[]});assert.equal(c.gwCallStatuses(d).length,2);
 const extras={answers:{Allgemein:{0:{question:'Was?',answer:'Fiktiv',status:'confirmed'},1:{question:'Entfällt?',answer:'Nein',status:'irrelevant'}}}};assert.equal(c.gwCallExtraNotes(extras,'Allgemein'),'Was? Fiktiv');
 c.fail(true);await assert.rejects(c.gwCallSaveData(ctx,'contact',{name:'Fehlversuch'},'9'));assert.equal(d.contact.value.name,'Fiktive Testperson');assert.equal(d.session.revision,'3');
 assert.ok(ui.includes('data-gw-call-open')&&ui.includes('gwCallHistoryPanel(callData)')&&ui.includes('gwCallTemplatePanel(options)')&&ui.includes('gw_erp_call_history'));
 const migration=read('supabase/compliance-staging/erp-call-assistant.sql');assert.ok(migration.includes('require_lease()')&&migration.includes('enable row level security')&&migration.includes('lv_save_record')&&migration.includes('budget_record')&&migration.includes('process_work_write_record')&&migration.includes('case_contact_add')&&migration.includes('process_schedule_write'));
 console.log('R21: Conversation draft, canonical mapping, revision, pending-data, failure and integration fixtures passed.');
})().catch(e=>{console.error(e);process.exitCode=1;});
